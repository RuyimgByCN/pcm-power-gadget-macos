# PCM Power Gadget for macOS

English | [简体中文](README.zh-CN.md)

[![Release](https://img.shields.io/github/v/release/RuyimgByCN/pcm-power-gadget-macos?color=F59E0B&label=Release)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/releases/latest)
[![Platform](https://img.shields.io/badge/macOS-12%20–%2026%20%7C%20Intel%20x86__64-0071C5)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/releases)
[![License](https://img.shields.io/badge/License-BSD--3--Clause-22C55E.svg)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/blob/main/LICENSE)
[![Stars](https://img.shields.io/github/stars/RuyimgByCN/pcm-power-gadget-macos?style=social)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/stargazers)

A modern native macOS (`x86_64`) desktop power, frequency, thermal, and performance monitor built on top of the latest **[Intel® Performance Counter Monitor (Intel® PCM)](https://github.com/intel/pcm)**. Designed as a modern successor to the discontinued **Intel Power Gadget**, with full support for **12th Gen+ Alder Lake / Raptor Lake hybrid P-Core & E-Core processors**.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/overview-dark-en.png" />
    <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/overview-light-en.png" />
    <img alt="PCM Power Gadget Overview Dashboard" src="docs/screenshots/overview-dark-en.png" width="100%" />
  </picture>
</p>

| Light Theme (Nordic Light) | Per-Core Monitor (P-Core / E-Core) | Performance Analysis (Cache / IMC / C-States / PMU) |
| :---: | :---: | :---: |
| ![Nordic Light Overview](docs/screenshots/overview-light-en.png) | ![Per-Core Monitor](docs/screenshots/percore-dark-en.png) | ![Performance Analysis](docs/screenshots/analysis-dark-en.png) |

## Features

- **Modern Intel PCM Backend**: Restores and upgrades `MacMSRDriver` on top of latest upstream `intel/pcm` (`8574a1f`), supporting hybrid `CPUID 0x1F` + `0x1A` topology (`Core` / `Atom`).
- **Native SwiftUI UI (`macOS 12+` & `macOS 14+`)**: Zero-Electron overhead (`PCM Power Gadget.app`) with two prebuilt variants:
  - **macOS 14.0+ (Sonoma – macOS 26)**: Native SwiftUI + Swift Charts + `MenuBarExtra` (`PCM-Power-Gadget-2.3.1-macOS14+.dmg`)
  - **macOS 12.0+ (Monterey – macOS 26)**: Pure SwiftUI `Canvas` Charts + AppKit `NSStatusItem` menu bar with zero `Charts.framework` dependency (`PCM-Power-Gadget-2.3.1-macOS12+.dmg`)
  - **5 Built-in Themes**: Switch anytime from the toolbar or menu bar popover (persisted across launches) — **System**, **Obsidian Dark**, **Intel Classic**, **Cyberpunk Neon**, and **Nordic Light**.
  - **Overview & Per-Core Drill-Down**: Live mini sparklines, progress bars, 4 real-time charts (**Power**, **Frequency**, **Temperature**, **Utilization & IPC**), and clickable per-core cards opening a live **Core Detail Sheet** (per-core TMA L1, Core C-States, `GIPS`, `Vcore`, `L2/L3 Hit %`).
  - **Performance Analysis Tab (`Analysis`)**:
    - **Topdown Microarchitecture Analysis (TMA L1/L2)**, **L2/L3 Cache & Vcore**, **Client IMC Bandwidth Split + Uncore/Ring Freq**, and **Core/Package C-States + SMI**.
    - **Custom PMU Event Profiler**: Live-switchable `PCM::CUSTOM_CORE_EVENTS` presets (**Default**, **Branch Prediction**, **L1D Cache & TLB Walks**, **Memory Hierarchy Hits**) + `GIPS` / `CoreIPC`.
  - **Hardware & Diagnostics Tab (`Hardware & API`)**:
    - **Real-Time & Sticky Throttle Diagnostics**: Live and historical sticky flags from `MSR 0x64F` / `THERM_STATUS` (**Thermal**, **PROCHOT**, **PL1/PL2**, **EDP**, **VR Thermal**).
    - **Specs, PSYS, HWP/EPP & Turbo Table**: Rated TDP, PL1/PL2 + **Tau time windows & Lock status**, **PSYS** platform power, **Intel Speed Shift (HWP / EPP)**, and `MSR_TURBO_RATIO_LIMIT` (`0x1AD`).
    - **Read-Only MSR Inspector & PCIe Browser**: Safe `#GP`-protected `rdmsr_carefully` query via `127.0.0.1` (`GET /msr`) and rootless IOKit `IOPCIDevice` explorer.
    - **Local Loopback HTTP / Prometheus Exporter**: Built-in `--http-port 9738` serving `http://127.0.0.1:9738/metrics`, `/json`, and `/msr`.
- **Bundled Intel PCM CLI Utilities**: Builds all 9 `x86_64` tools under `build/bin/`: `pcm`, `pcm-power`, `pcm-memory`, `pcm-core`, `pcm-msr`, `pcm-pcicfg`, `pcm-latency`, `pcm-mmio`, and `pcm-raw`.
- **Per-Core Monitor & Menu Bar Readout**: Inspect individual P-Core / E-Core frequencies, utilization, and temperatures, plus live compact stats in the macOS menu bar.
- **PowerLog-Compatible CSV Export**: Record and export telemetry directly to `.csv`.
- **Auto Localization**: Automatically adapts to **English** and **Simplified Chinese (`zh-Hans`)** based on macOS system language.
- **Packaged as DMG**: Self-contained DMGs bundling `.app`, `PcmMsrDriver.kext`, `pcm-gadget-core`, and helper scripts.

## Requirements

- **Hardware**: Intel `x86_64` Mac (or Intel-based macOS environment; Apple Silicon is not supported as hardware Intel MSR/PMU counters are required).
- **OS**: **macOS 12.0 (Monterey) – macOS 26** (`PCM-Power-Gadget-2.3.1-macOS12+.dmg` runs on macOS 12.0+; `PCM-Power-Gadget-2.3.1-macOS14+.dmg` uses native Swift Charts for macOS 14.0+; tested on **macOS 26 / Darwin 25.6** with **12th Gen Intel Core i9-12900H**).
- **KEXT Loading**: Because `PcmMsrDriver.kext` is locally built and unsigned (no Apple KEXT Developer ID), **SIP Kext Signing must be disabled** (`csrutil enable --without kext` or custom SIP configuration) and extension loading may require approval in *System Settings → Privacy & Security*.
- **Build Toolchain**: Xcode (with macOS SDK `Kernel.framework`), `clang++`, `swiftc`, `make`, `python3` (no Homebrew or CMake required).

## Quick Start (Clone & Build)

```bash
git clone --recursive https://github.com/RuyimgByCN/pcm-power-gadget-macos.git
cd pcm-power-gadget-macos

# Applies patches/pcm-macos-port.patch to pcm/ and builds kext, lib, cli, core, both apps (macOS 14+ & 12+), and DMGs
make -j8 all
```

If you only want individual targets:

```bash
make setup        # Apply macOS port patch to pcm/ submodule
make kext         # Build build/PcmMsrDriver.kext
make lib cli      # Build libPcmMsr.dylib, libpcm.a, and all 9 PCM CLIs (pcm, pcm-power, pcm-memory, pcm-core, pcm-msr, pcm-pcicfg, pcm-latency, pcm-mmio, pcm-raw)
make core         # Build build/bin/pcm-gadget-core
make app          # Build build/PCM Power Gadget.app (macOS 14+, Swift Charts)
make app-macos12  # Build build/macos12/PCM Power Gadget.app (macOS 12+, SwiftUI Canvas)
make dmg          # Package build/PCM-Power-Gadget-2.3.1-macOS14+.dmg
make dmg-macos12  # Package build/PCM-Power-Gadget-2.3.1-macOS12+.dmg
```

## Installation & Usage

### 1. GUI App (DMG)
1. Download the DMG matching your macOS version:
   - **macOS 14.0+ (Sonoma / Sequoia / 26)**: `PCM-Power-Gadget-2.3.1-macOS14+.dmg`
   - **macOS 12.0+ (Monterey / Ventura – macOS 26)**: `PCM-Power-Gadget-2.3.1-macOS12+.dmg`
   Open the DMG and drag **PCM Power Gadget.app** into **Applications**.
2. Launch **PCM Power Gadget** and click **Start Hardware** (prompts once for administrator privileges to load `PcmMsrDriver.kext` and start the `pcm-gadget-core` daemon on a read-only Unix socket).
3. You can also click **Demo** to preview the UI without loading the kernel driver.

### 2. CLI Tools
```bash
sudo ./scripts/install-kext.sh
sudo ./build/bin/pcm 1
sudo ./build/bin/pcm-power
sudo ./build/bin/pcm-memory
sudo ./build/bin/pcm-gadget-core --interval 1000 --http-port 9738 --count 5
```

### 3. Uninstall KEXT
```bash
sudo ./scripts/unload-kext.sh
# or if installed in /Applications:
sudo "/Applications/PCM Power Gadget.app/Contents/Resources/scripts/unload-kext.sh"
```

## Repository Structure

```text
├── Makefile                        # Native Xcode toolchain build & DMG packaging
├── patches/pcm-macos-port.patch    # Complete macOS port + MacMSRDriver diff over intel/pcm
├── pcm/                            # Upstream intel/pcm submodule (pinned at 8574a1f)
├── gadget-core/pcm-gadget-core.cpp # Root telemetry daemon & NDJSON/CSV streaming engine
├── macos-app/                      # Native SwiftUI + Swift Charts app & en/zh-Hans strings
└── scripts/                        # Patch, KEXT install/unload, daemon helper, and DMG scripts
```

## Architecture & Safety Notes

- **Safe MSR Reads**: Kernel driver reads MSRs via XNU's `#GP`-protected `rdmsr_carefully`.
- **Allowlisted & Hybrid-Safe MSR Writes**: Kernel writes are restricted to PCM PMU/monitoring MSRs, probed on the target core via `rdmsr_carefully`, and `IA32_CR_PERF_GLOBAL_CTRL` / `IA32_CR_FIXED_CTR_CTRL` bitmasks are sanitized per core via `CPUID 0xA` so P-Core-only bits are never written to E-Cores.
- **64-bit MMIO & Bounds Checks**: Supports 64-bit physical MMIO mapping with per-client address-range validation and `IOLock` synchronization on PCI config I/O ports.

## License

[BSD 3-Clause License](LICENSE) — built on [Intel® PCM](https://github.com/intel/pcm).
