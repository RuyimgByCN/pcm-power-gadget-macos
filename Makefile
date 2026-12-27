# Root Makefile for PCM Power Gadget (macOS x86_64)
# Zero external dependencies: uses Xcode clang/clang++, swiftc, libtool/ar, iconutil.

SHELL := /bin/zsh
SDKROOT := $(shell xcrun --sdk macosx --show-sdk-path)
CC := clang
CXX := clang++
SWIFTC := swiftc
MIN_MACOS_C := 12.0

ROOT_DIR := $(CURDIR)
PCM_SRC := $(ROOT_DIR)/pcm/src
MAC_MSR_DIR := $(PCM_SRC)/MacMSRDriver
KEXT_SRC := $(MAC_MSR_DIR)/PcmMsr
BUILD_DIR := $(ROOT_DIR)/build
OBJ_DIR := $(BUILD_DIR)/obj
LIB_DIR := $(BUILD_DIR)/lib
BIN_DIR := $(BUILD_DIR)/bin

# ---------------------------------------------------------------------------
# 1. Kernel Extension: PcmMsrDriver.kext
# ---------------------------------------------------------------------------
KEXT_BUNDLE := $(BUILD_DIR)/PcmMsrDriver.kext
KEXT_BIN := $(KEXT_BUNDLE)/Contents/MacOS/PcmMsrDriver
KEXT_PLIST := $(KEXT_BUNDLE)/Contents/Info.plist
KEXT_OBJ := $(OBJ_DIR)/kext

KEXT_COMMON_FLAGS := -arch x86_64 -isysroot $(SDKROOT) -mmacosx-version-min=$(MIN_MACOS_C) -mkernel -ffreestanding \
	-fno-builtin -fno-common -O2 -Wall -Wextra -Wno-unused-parameter -Wno-sign-conversion \
	-DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT -DUSER_KERNEL_SHARED \
	-I$(SDKROOT)/System/Library/Frameworks/Kernel.framework/Headers \
	-I$(KEXT_SRC) -I$(PCM_SRC)

KEXT_CXXFLAGS := $(KEXT_COMMON_FLAGS) -std=c++17 -fapple-kext -fno-exceptions -fno-rtti
KEXT_CFLAGS := $(KEXT_COMMON_FLAGS) -std=c11

KEXT_OBJS := \
	$(KEXT_OBJ)/PcmMsr.o \
	$(KEXT_OBJ)/PcmMsrClient.o \
	$(KEXT_OBJ)/PcmMsrDriver_info.o

# ---------------------------------------------------------------------------
# 2. Userspace Driver Library & Intel PCM Core Library
# ---------------------------------------------------------------------------
PCM_MSR_DYLIB := $(LIB_DIR)/libPcmMsr.dylib
PCM_STATIC_LIB := $(LIB_DIR)/libpcm.a
PCM_OBJ := $(OBJ_DIR)/pcm

PCM_CXXFLAGS := -arch x86_64 -isysroot $(SDKROOT) -mmacosx-version-min=$(MIN_MACOS_C) -std=c++17 -O2 -fPIC -Wall -Wextra \
	-Wno-unused-parameter -Wno-sign-compare \
	-DPCM_SILENT \
	-I$(PCM_SRC) -I$(MAC_MSR_DIR) -I$(PCM_SRC)/pugixml/src

PCM_COMMON_SRCS := \
	$(PCM_SRC)/pcm-accel-common.cpp \
	$(PCM_SRC)/msr.cpp \
	$(PCM_SRC)/cpucounters.cpp \
	$(PCM_SRC)/cputopology.cpp \
	$(PCM_SRC)/pci.cpp \
	$(PCM_SRC)/mmio.cpp \
	$(PCM_SRC)/tpmi.cpp \
	$(PCM_SRC)/pmt.cpp \
	$(PCM_SRC)/bw.cpp \
	$(PCM_SRC)/utils.cpp \
	$(PCM_SRC)/topology.cpp \
	$(PCM_SRC)/debug.cpp \
	$(PCM_SRC)/threadpool.cpp \
	$(PCM_SRC)/uncore_pmu_discovery.cpp \
	$(PCM_SRC)/pcm-iio-pmu.cpp \
	$(PCM_SRC)/pcm-iio-topology.cpp \
	$(PCM_SRC)/lspci.cpp \
	$(PCM_SRC)/dashboard.cpp \
	$(PCM_SRC)/resctrl.cpp \
	$(PCM_SRC)/pugixml/src/pugixml.cpp

PCM_COMMON_OBJS := $(patsubst $(PCM_SRC)/%.cpp,$(PCM_OBJ)/%.o,$(PCM_COMMON_SRCS))

# ---------------------------------------------------------------------------
# 3. CLI Utilities & Telemetry Core
# ---------------------------------------------------------------------------
PCM_CLI := $(BIN_DIR)/pcm
PCM_POWER_CLI := $(BIN_DIR)/pcm-power
PCM_MEMORY_CLI := $(BIN_DIR)/pcm-memory
PCM_CORE_CLI := $(BIN_DIR)/pcm-core
PCM_MSR_CLI := $(BIN_DIR)/pcm-msr
PCM_PCICFG_CLI := $(BIN_DIR)/pcm-pcicfg
PCM_LATENCY_CLI := $(BIN_DIR)/pcm-latency
PCM_MMIO_CLI := $(BIN_DIR)/pcm-mmio
PCM_RAW_CLI := $(BIN_DIR)/pcm-raw
GADGET_CORE := $(BIN_DIR)/pcm-gadget-core

CLI_LDFLAGS := -arch x86_64 -isysroot $(SDKROOT) -mmacosx-version-min=$(MIN_MACOS_C) -L$(LIB_DIR) -lPcmMsr \
	-framework IOKit -framework CoreFoundation -lpthread \
	-Wl,-rpath,@executable_path/../lib -Wl,-rpath,@executable_path/../Frameworks

# ---------------------------------------------------------------------------
# 4. Native macOS GUI App: PCM Power Gadget.app (macOS 14+ & macOS 12+)
# ---------------------------------------------------------------------------
APP_VERSION := 2.4.0
APP_BUNDLE := $(BUILD_DIR)/PCM Power Gadget.app
APP_BUNDLE_MACOS12 := $(BUILD_DIR)/macos12/PCM Power Gadget.app
APP_STAMP := $(OBJ_DIR)/app.built
APP_STAMP_MACOS12 := $(OBJ_DIR)/app-macos12.built
DMG_PATH := $(BUILD_DIR)/PCM-Power-Gadget-$(APP_VERSION)-macOS14+.dmg
DMG_PATH_MACOS12 := $(BUILD_DIR)/PCM-Power-Gadget-$(APP_VERSION)-macOS12+.dmg
APP_DIR := $(ROOT_DIR)/macos-app
APP_SHARED_SRCS := \
	$(APP_DIR)/Sources/Localization.swift \
	$(APP_DIR)/Sources/Theme.swift \
	$(APP_DIR)/Sources/TelemetryModels.swift \
	$(APP_DIR)/Sources/TelemetryClient.swift \
	$(APP_DIR)/Sources/UpdateChecker.swift \
	$(APP_DIR)/Sources/HardwareInspector.swift \
	$(APP_DIR)/Sources/AnalysisViews.swift \
	$(APP_DIR)/Sources/DashboardView.swift \
	$(APP_DIR)/Sources/DashboardChrome.swift
APP_SRCS := \
	$(APP_SHARED_SRCS) \
	$(APP_DIR)/Sources/ChartsView.swift \
	$(APP_DIR)/Sources/AppMain.swift
APP_SRCS_MACOS12 := \
	$(APP_SHARED_SRCS) \
	$(APP_DIR)/Sources/ChartsViewMacOS12.swift \
	$(APP_DIR)/Sources/AppMainMacOS12.swift
APP_L10N := \
	$(APP_DIR)/Resources/en.lproj/Localizable.strings \
	$(APP_DIR)/Resources/zh-Hans.lproj/Localizable.strings
APP_ICNS := $(OBJ_DIR)/AppIcon.icns
SWIFT_MODULE_CACHE := $(OBJ_DIR)/swift-module-cache
PATCH_STAMP := $(OBJ_DIR)/pcm.patched
MACMSR_GENERATED := \
	$(KEXT_SRC)/PcmMsr.cpp \
	$(KEXT_SRC)/PcmMsrClient.cpp \
	$(KEXT_SRC)/PcmMsrDriver_info.c \
	$(KEXT_SRC)/PcmMsr-Info.plist \
	$(MAC_MSR_DIR)/MSRAccessor.cpp \
	$(MAC_MSR_DIR)/PCIDriverInterface.cpp

.PHONY: all setup kext lib cli core app app-macos12 dmg dmg-macos12 clean

all: kext lib cli core app app-macos12 dmg dmg-macos12

setup: $(PATCH_STAMP)

$(PATCH_STAMP): $(ROOT_DIR)/patches/pcm-macos-port.patch $(ROOT_DIR)/scripts/apply-pcm-patch.sh
	@mkdir -p $(OBJ_DIR)
	$(ROOT_DIR)/scripts/apply-pcm-patch.sh
	@touch $@

$(MACMSR_GENERATED): $(PATCH_STAMP)
	@test -f $@

# --- KEXT ---
kext: $(KEXT_BIN) $(KEXT_PLIST)

$(KEXT_OBJ)/%.o: $(KEXT_SRC)/%.cpp
	@mkdir -p $(dir $@)
	$(CXX) $(KEXT_CXXFLAGS) -c $< -o $@

$(KEXT_OBJ)/%.o: $(KEXT_SRC)/%.c
	@mkdir -p $(dir $@)
	$(CC) $(KEXT_CFLAGS) -c $< -o $@

$(KEXT_BIN): $(KEXT_OBJS)
	@mkdir -p $(dir $@)
	$(CXX) -arch x86_64 -isysroot $(SDKROOT) -mmacosx-version-min=$(MIN_MACOS_C) -mkernel -nostdlib \
		-Xlinker -kext -Xlinker -export_dynamic \
		$(KEXT_OBJS) -lkmodc++ -lkmod -lcc_kext -o $@

$(KEXT_PLIST): $(KEXT_SRC)/PcmMsr-Info.plist
	@mkdir -p $(dir $@)
	cp $< $@

# --- Libraries ---
lib: $(PCM_MSR_DYLIB) $(PCM_STATIC_LIB)

$(PCM_OBJ)/MacMSRDriver/%.o: $(MAC_MSR_DIR)/%.cpp
	@mkdir -p $(dir $@)
	$(CXX) $(PCM_CXXFLAGS) -c $< -o $@

$(PCM_MSR_DYLIB): $(PCM_OBJ)/MacMSRDriver/MSRAccessor.o $(PCM_OBJ)/MacMSRDriver/PCIDriverInterface.o
	@mkdir -p $(dir $@)
	$(CXX) -arch x86_64 -isysroot $(SDKROOT) -mmacosx-version-min=$(MIN_MACOS_C) -dynamiclib \
		-install_name @rpath/libPcmMsr.dylib \
		$^ -framework IOKit -framework CoreFoundation -o $@

$(PCM_OBJ)/%.o: $(PCM_SRC)/%.cpp $(PATCH_STAMP)
	@mkdir -p $(dir $@)
	$(CXX) $(PCM_CXXFLAGS) -c $< -o $@

$(PCM_STATIC_LIB): $(PCM_COMMON_OBJS)
	@mkdir -p $(dir $@)
	rm -f $@
	ar rcs $@ $^

# --- CLI Tools ---
cli: $(PCM_CLI) $(PCM_POWER_CLI) $(PCM_MEMORY_CLI) $(PCM_CORE_CLI) $(PCM_MSR_CLI) $(PCM_PCICFG_CLI) $(PCM_LATENCY_CLI) $(PCM_MMIO_CLI) $(PCM_RAW_CLI)

$(PCM_CLI): $(PCM_SRC)/pcm.cpp $(PCM_STATIC_LIB) $(PCM_MSR_DYLIB) $(PATCH_STAMP)
	@mkdir -p $(dir $@)
	$(CXX) $(PCM_CXXFLAGS) $< $(PCM_STATIC_LIB) $(CLI_LDFLAGS) -o $@

$(PCM_RAW_CLI): $(PCM_SRC)/pcm-raw.cpp $(PCM_SRC)/event-resolver.cpp $(PCM_SRC)/simdjson/singleheader/simdjson.cpp $(PCM_STATIC_LIB) $(PCM_MSR_DYLIB) $(PATCH_STAMP)
	@mkdir -p $(dir $@)
	$(CXX) $(PCM_CXXFLAGS) -I$(PCM_SRC)/simdjson/singleheader \
		$(PCM_SRC)/pcm-raw.cpp $(PCM_SRC)/event-resolver.cpp $(PCM_SRC)/simdjson/singleheader/simdjson.cpp \
		$(PCM_STATIC_LIB) $(CLI_LDFLAGS) -o $@

$(BIN_DIR)/pcm-%: $(PCM_SRC)/pcm-%.cpp $(PCM_STATIC_LIB) $(PCM_MSR_DYLIB) $(PATCH_STAMP)
	@mkdir -p $(dir $@)
	$(CXX) $(PCM_CXXFLAGS) $< $(PCM_STATIC_LIB) $(CLI_LDFLAGS) -o $@

# --- Telemetry Core ---
core: $(GADGET_CORE)

$(GADGET_CORE): $(ROOT_DIR)/gadget-core/pcm-gadget-core.cpp $(PCM_STATIC_LIB) $(PCM_MSR_DYLIB) $(PATCH_STAMP)
	@mkdir -p $(dir $@)
	$(CXX) $(PCM_CXXFLAGS) $< $(PCM_STATIC_LIB) $(CLI_LDFLAGS) -o $@

# --- GUI App (macOS 14+ & macOS 12+) ---
app: $(APP_STAMP)
app-macos12: $(APP_STAMP_MACOS12)

$(APP_ICNS): $(APP_DIR)/Resources/generate_icon.py
	@mkdir -p $(OBJ_DIR)
	python3 $(APP_DIR)/Resources/generate_icon.py $@

$(APP_STAMP): $(APP_SRCS) $(APP_L10N) $(APP_DIR)/Info.plist $(APP_ICNS) $(GADGET_CORE) $(PCM_MSR_DYLIB) $(KEXT_BIN) $(KEXT_PLIST)
	@mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	@mkdir -p "$(APP_BUNDLE)/Contents/Helpers"
	@mkdir -p "$(APP_BUNDLE)/Contents/Frameworks"
	@mkdir -p "$(APP_BUNDLE)/Contents/Resources/scripts"
	@mkdir -p "$(SWIFT_MODULE_CACHE)"
	$(SWIFTC) -target x86_64-apple-macosx14.0 -sdk $(SDKROOT) -O -parse-as-library \
		-module-cache-path "$(SWIFT_MODULE_CACHE)" \
		-Xcc -fmodules-cache-path="$(SWIFT_MODULE_CACHE)" \
		-framework SwiftUI -framework Charts -framework AppKit -framework IOKit \
		$(APP_SRCS) -o "$(APP_BUNDLE)/Contents/MacOS/PCMPowerGadget"
	cp "$(APP_DIR)/Info.plist" "$(APP_BUNDLE)/Contents/Info.plist"
	cp "$(APP_ICNS)" "$(APP_BUNDLE)/Contents/Resources/AppIcon.icns"
	rm -rf "$(APP_BUNDLE)/Contents/Resources/en.lproj" "$(APP_BUNDLE)/Contents/Resources/zh-Hans.lproj"
	cp -R "$(APP_DIR)/Resources/en.lproj" "$(APP_BUNDLE)/Contents/Resources/"
	cp -R "$(APP_DIR)/Resources/zh-Hans.lproj" "$(APP_BUNDLE)/Contents/Resources/"
	cp "$(GADGET_CORE)" "$(APP_BUNDLE)/Contents/Helpers/pcm-gadget-core"
	cp "$(PCM_MSR_DYLIB)" "$(APP_BUNDLE)/Contents/Frameworks/libPcmMsr.dylib"
	rm -rf "$(APP_BUNDLE)/Contents/Resources/PcmMsrDriver.kext"
	cp -R "$(KEXT_BUNDLE)" "$(APP_BUNDLE)/Contents/Resources/PcmMsrDriver.kext"
	cp "$(ROOT_DIR)/scripts/"*.sh "$(APP_BUNDLE)/Contents/Resources/scripts/"
	chmod +x "$(APP_BUNDLE)/Contents/Helpers/pcm-gadget-core" "$(APP_BUNDLE)/Contents/Resources/scripts/"*.sh
	codesign --force --sign - "$(APP_BUNDLE)/Contents/Frameworks/libPcmMsr.dylib"
	codesign --force --sign - "$(APP_BUNDLE)/Contents/Helpers/pcm-gadget-core"
	codesign --force --sign - "$(APP_BUNDLE)/Contents/MacOS/PCMPowerGadget"
	codesign --force --sign - "$(APP_BUNDLE)"
	touch $@

$(APP_STAMP_MACOS12): $(APP_SRCS_MACOS12) $(APP_L10N) $(APP_DIR)/Info-macOS12.plist $(APP_ICNS) $(GADGET_CORE) $(PCM_MSR_DYLIB) $(KEXT_BIN) $(KEXT_PLIST)
	@mkdir -p "$(APP_BUNDLE_MACOS12)/Contents/MacOS"
	@mkdir -p "$(APP_BUNDLE_MACOS12)/Contents/Helpers"
	@mkdir -p "$(APP_BUNDLE_MACOS12)/Contents/Frameworks"
	@mkdir -p "$(APP_BUNDLE_MACOS12)/Contents/Resources/scripts"
	@mkdir -p "$(SWIFT_MODULE_CACHE)"
	$(SWIFTC) -target x86_64-apple-macosx12.0 -sdk $(SDKROOT) -O -parse-as-library \
		-module-cache-path "$(SWIFT_MODULE_CACHE)" \
		-Xcc -fmodules-cache-path="$(SWIFT_MODULE_CACHE)" \
		-framework SwiftUI -framework AppKit -framework IOKit \
		$(APP_SRCS_MACOS12) -o "$(APP_BUNDLE_MACOS12)/Contents/MacOS/PCMPowerGadget"
	cp "$(APP_DIR)/Info-macOS12.plist" "$(APP_BUNDLE_MACOS12)/Contents/Info.plist"
	cp "$(APP_ICNS)" "$(APP_BUNDLE_MACOS12)/Contents/Resources/AppIcon.icns"
	rm -rf "$(APP_BUNDLE_MACOS12)/Contents/Resources/en.lproj" "$(APP_BUNDLE_MACOS12)/Contents/Resources/zh-Hans.lproj"
	cp -R "$(APP_DIR)/Resources/en.lproj" "$(APP_BUNDLE_MACOS12)/Contents/Resources/"
	cp -R "$(APP_DIR)/Resources/zh-Hans.lproj" "$(APP_BUNDLE_MACOS12)/Contents/Resources/"
	cp "$(GADGET_CORE)" "$(APP_BUNDLE_MACOS12)/Contents/Helpers/pcm-gadget-core"
	cp "$(PCM_MSR_DYLIB)" "$(APP_BUNDLE_MACOS12)/Contents/Frameworks/libPcmMsr.dylib"
	rm -rf "$(APP_BUNDLE_MACOS12)/Contents/Resources/PcmMsrDriver.kext"
	cp -R "$(KEXT_BUNDLE)" "$(APP_BUNDLE_MACOS12)/Contents/Resources/PcmMsrDriver.kext"
	cp "$(ROOT_DIR)/scripts/"*.sh "$(APP_BUNDLE_MACOS12)/Contents/Resources/scripts/"
	chmod +x "$(APP_BUNDLE_MACOS12)/Contents/Helpers/pcm-gadget-core" "$(APP_BUNDLE_MACOS12)/Contents/Resources/scripts/"*.sh
	codesign --force --sign - "$(APP_BUNDLE_MACOS12)/Contents/Frameworks/libPcmMsr.dylib"
	codesign --force --sign - "$(APP_BUNDLE_MACOS12)/Contents/Helpers/pcm-gadget-core"
	codesign --force --sign - "$(APP_BUNDLE_MACOS12)/Contents/MacOS/PCMPowerGadget"
	codesign --force --sign - "$(APP_BUNDLE_MACOS12)"
	touch $@

# --- DMG Installers ---
dmg: $(DMG_PATH)
dmg-macos12: $(DMG_PATH_MACOS12)

$(DMG_PATH): $(APP_STAMP) $(ROOT_DIR)/scripts/build-dmg.sh
	$(ROOT_DIR)/scripts/build-dmg.sh "$(APP_VERSION)" "$(APP_BUNDLE)" "$(DMG_PATH)" "dmg-stage-macos14" "macOS 14.0+ (Sonoma - macOS 26, Swift Charts)"

$(DMG_PATH_MACOS12): $(APP_STAMP_MACOS12) $(ROOT_DIR)/scripts/build-dmg.sh
	$(ROOT_DIR)/scripts/build-dmg.sh "$(APP_VERSION)" "$(APP_BUNDLE_MACOS12)" "$(DMG_PATH_MACOS12)" "dmg-stage-macos12" "macOS 12.0+ (Monterey - macOS 26, SwiftUI Canvas)"

clean:
	rm -rf $(BUILD_DIR)
