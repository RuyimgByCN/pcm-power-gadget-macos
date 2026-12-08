# PCM Power Gadget for macOS

[English](README.md) | 简体中文

基于最新版 **[Intel® Performance Counter Monitor (Intel® PCM)](https://github.com/intel/pcm)** 移植的原生 macOS（`x86_64`）功耗、频率、温度与性能监控工具，用于替代已停更的 **Intel Power Gadget**，并原生支持 **Intel 第 12 代及更新混合架构（P-Core / E-Core）**。

## 核心特性

- **新版 Intel PCM 底座**：基于最新上游 `intel/pcm`（`8574a1f`）恢复并升级 `MacMSRDriver`，内核态每核解析 `CPUID 0x1F` 与 `0x1A` 混合核心拓扑。
- **原生 SwiftUI 界面（提供 `macOS 14+` 与 `macOS 12+` 双安装包）**：零 Electron/Python 后台开销：
  - **macOS 14.0+（Sonoma ～ macOS 26）**：原生 SwiftUI + Swift Charts + `MenuBarExtra`（`PCM-Power-Gadget-2.1.0-macOS14+.dmg`）
  - **macOS 12.0+（Monterey ～ macOS 26）**：纯 SwiftUI `Canvas` 自绘曲线 + AppKit `NSStatusItem` 菜单栏，无 `Charts.framework` 依赖（`PCM-Power-Gadget-2.1.0-macOS12+.dmg`）
  - **5 套内置主题**：工具栏与菜单栏弹窗均支持一键切换并自动记住偏好——**跟随系统（System）**、**曜石暗黑（Obsidian Dark）**、**经典英特尔蓝（Intel Classic）**、**赛博霓虹（Cyberpunk Neon）**、**北欧浅灰（Nordic Light）**。
  - **Sparkline 指标卡与四大实时曲线**：
    - **功耗变化**：Package 封装总功耗、IA 核心（PP0）、GT 核显（PP1）、DRAM 内存 + PL1 功耗墙参考线
    - **CPU 频率**：P 核平均、E 核平均、全核平均、单核峰值 + 基准频率参考线
    - **温度监控**：封装与最热核心温度 + `TjMax` 警戒线
    - **利用率与能效**：C0 活动驻留率（%）、IPC、封装 C-State 与内存读写带宽
- **逐核监控与菜单栏实时读数**：支持切换 P-Core / E-Core 逐核卡片视图，以及顶部菜单栏实时显示 `⚡ 功耗 · 频率 · 温度`。
- **PowerLog 兼容 CSV 导出**：支持一键录制并导出标准 CSV 日志。
- **自动双语切换**：根据系统语言自动切换 **简体中文（`zh-Hans`）** 与 **英文（`en`）**。
- **DMG 一体化安装包**：生成 `PCM-Power-Gadget-2.1.0-macOS14+.dmg` 与 `PCM-Power-Gadget-2.1.0-macOS12+.dmg`，均内置 `.app`、驱动 `PcmMsrDriver.kext`、采集服务与运维脚本。

## 运行与编译要求

- **硬件**：Intel `x86_64` Mac（Apple Silicon M 系列不适用，因硬件依赖 Intel MSR/PMU 计数器）。
- **系统**：**macOS 12.0 (Monterey) ～ macOS 26**（macOS 12/13 请下载 `macOS12+` 包，macOS 14+ 推荐下载 `macOS14+` 包；已在 **macOS 26 / Darwin 25.6 + Intel Core i9-12900H** 验证编译与驱动链接）。
- **SIP 设置**：`PcmMsrDriver.kext` 为本地自编译未签名内核扩展，加载前需关闭 SIP 的 Kext 签名校验（`Kext Signing: disabled`），并在「系统设置 → 隐私与安全性」中按提示允许。
- **编译环境**：仅需 Xcode（含 macOS SDK `Kernel.framework`）、`clang++`、`swiftc`、`make`、`python3`，无需 Homebrew 或 CMake。

## 克隆与编译

```bash
git clone --recursive https://github.com/RuyimgByCN/pcm-power-gadget-macos.git
cd pcm-power-gadget-macos

# 自动将 patches/pcm-macos-port.patch 应用到 pcm/ 并编译驱动、核心库、CLI、双版本 App 与 DMG
make -j8 all
```

也可以按模块单独编译：

```bash
make setup        # 将 macOS 适配补丁应用到 pcm/ 子模块
make kext         # 编译 build/PcmMsrDriver.kext
make lib cli      # 编译 libPcmMsr.dylib、libpcm.a、pcm、pcm-power
make core         # 编译采集引擎 build/bin/pcm-gadget-core
make app          # 编译打包 build/PCM Power Gadget.app (macOS 14+, Swift Charts)
make app-macos12  # 编译打包 build/macos12/PCM Power Gadget.app (macOS 12+, SwiftUI Canvas)
make dmg          # 生成 build/PCM-Power-Gadget-2.1.0-macOS14+.dmg
make dmg-macos12  # 生成 build/PCM-Power-Gadget-2.1.0-macOS12+.dmg
```

## 安装与使用

### 1. GUI 桌面版（DMG）
1. 按你的系统版本选择对应安装包：
   - **macOS 14.0+（Sonoma / Sequoia / macOS 26）**：`PCM-Power-Gadget-2.1.0-macOS14+.dmg`
   - **macOS 12.0+（Monterey / Ventura ～ macOS 26）**：`PCM-Power-Gadget-2.1.0-macOS12+.dmg`
   打开 DMG，将 **PCM Power Gadget.app** 拖入 **Applications**。
2. 运行 **PCM Power Gadget**，点击右上角 **启动硬件采集** 并输入管理员密码，即可自动安装加载内置的 `PcmMsrDriver.kext` 并开始实时监控（默认采样间隔 `1000 ms`）。
3. 未加载驱动时也可以点击 **演示** 预览完整界面。

### 2. 命令行工具
```bash
sudo ./scripts/install-kext.sh
sudo ./build/bin/pcm 1
sudo ./build/bin/pcm-power
sudo ./build/bin/pcm-gadget-core --interval 1000 --count 5
```

### 3. 卸载驱动
```bash
sudo ./scripts/unload-kext.sh
# 若已拖入 /Applications：
sudo "/Applications/PCM Power Gadget.app/Contents/Resources/scripts/unload-kext.sh"
```

## 仓库结构

```text
├── Makefile                        # 原生 Xcode 工具链构建与 DMG 打包脚本
├── patches/pcm-macos-port.patch    # 基于上游 intel/pcm 的完整 macOS 移植补丁
├── pcm/                            # 上游 intel/pcm 子模块（锁定于 8574a1f）
├── gadget-core/pcm-gadget-core.cpp # root 守护进程与 NDJSON/CSV 实时遥测引擎
├── macos-app/                      # 原生 SwiftUI + Swift Charts 界面与中英本地化
└── scripts/                        # 补丁应用、驱动加载/卸载、守护进程与 DMG 脚本
```

## 许可协议

遵循 [BSD 3-Clause License](LICENSE)，核心计数器与硬件适配基于 [Intel® PCM](https://github.com/intel/pcm)。
