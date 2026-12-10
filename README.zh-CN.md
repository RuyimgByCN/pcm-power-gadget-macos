# PCM Power Gadget for macOS

[English](README.md) | 简体中文

[![Release](https://img.shields.io/github/v/release/RuyimgByCN/pcm-power-gadget-macos?color=F59E0B&label=最新版本)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/releases/latest)
[![Platform](https://img.shields.io/badge/macOS-12%20–%2026%20%7C%20Intel%20x86__64-0071C5)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/releases)
[![License](https://img.shields.io/badge/License-BSD--3--Clause-22C55E.svg)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/blob/main/LICENSE)
[![Stars](https://img.shields.io/github/stars/RuyimgByCN/pcm-power-gadget-macos?style=social)](https://github.com/RuyimgByCN/pcm-power-gadget-macos/stargazers)

基于最新版 **[Intel® Performance Counter Monitor (Intel® PCM)](https://github.com/intel/pcm)** 移植的原生 macOS（`x86_64`）功耗、频率、温度与性能监控工具，用于替代已停更的 **Intel Power Gadget**，并原生支持 **Intel 第 12 代及更新混合架构（P-Core / E-Core）**。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/overview-dark-zh.png" />
    <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/overview-light-zh.png" />
    <img alt="PCM Power Gadget 主界面" src="docs/screenshots/overview-dark-zh.png" width="100%" />
  </picture>
</p>

| 浅色主题（北欧浅灰） | 逐核监控（P 核 / E 核） | 性能剖析（缓存 / IMC / C-State / PMU） |
| :---: | :---: | :---: |
| ![北欧浅灰总览](docs/screenshots/overview-light-zh.png) | ![逐核监控](docs/screenshots/percore-dark-zh.png) | ![性能剖析](docs/screenshots/analysis-dark-zh.png) |

## 核心特性

- **新版 Intel PCM 底座**：基于最新上游 `intel/pcm`（`8574a1f`）恢复并升级 `MacMSRDriver`，内核态每核解析 `CPUID 0x1F` 与 `0x1A` 混合核心拓扑。
- **原生 SwiftUI 界面（提供 `macOS 14+` 与 `macOS 12+` 双安装包）**：零 Electron/Python 后台开销：
  - **macOS 14.0+（Sonoma ～ macOS 26）**：原生 SwiftUI + Swift Charts + `MenuBarExtra`（`PCM-Power-Gadget-2.3.1-macOS14+.dmg`）
  - **macOS 12.0+（Monterey ～ macOS 26）**：纯 SwiftUI `Canvas` 自绘曲线 + AppKit `NSStatusItem` 菜单栏，无 `Charts.framework` 依赖（`PCM-Power-Gadget-2.3.1-macOS12+.dmg`）
  - **5 套内置主题**：工具栏与菜单栏弹窗均支持一键切换并自动记住偏好——**跟随系统（System）**、**曜石暗黑（Obsidian Dark）**、**经典英特尔蓝（Intel Classic）**、**赛博霓虹（Cyberpunk Neon）**、**北欧浅灰（Nordic Light）**。
  - **总览与逐核下钻**：KPI 指标卡集成 Sparkline 趋势与进度条，实时绘制四大曲线；逐核监控卡片点击可弹出 **单核详情面板**（单核 TMA L1、单核 C-State、`GIPS`、`Vcore`、`L2/L3 命中率`）。
  - **性能剖析标签页（`性能剖析`）**：
    - **Topdown TMA L1/L2 微架构瓶颈**、**L2/L3 缓存命中率与 Vcore 电压**、**IMC 内存带宽细分（IA / GT / IO）+ Uncore 频率**、**核心/封装 C-State 深睡与 SMI 中断**。
    - **自定义 PMU 事件预设（`PCM::CUSTOM_CORE_EVENTS`）**：支持在线切换 **默认模式 / 分支预测失败 / L1D 缓存与 TLB 页表 / 各级缓存内存命中** 预设并实时查看 `GIPS` 与 `CoreIPC`。
  - **硬件诊断与外部接口标签页（`硬件与服务`）**：
    - **实时与历史撞墙降频指示灯**：基于 `MSR 0x64F` 与温度状态寄存器同时展示 **当前触发态** 与 **历史粘滞曾触发标志**。
    - **PSYS 整机功耗、HWP / EPP 与睿频表**：显示 **PSYS** 平台总功耗、PL1/PL2 **Tau 时间窗与锁定状态**、**Intel Speed Shift（HWP/EPP）** 及 `MSR_TURBO_RATIO_LIMIT`（`0x1AD`）。
    - **只读 MSR 浏览器 & PCIe 设备列表**：通过 `127.0.0.1` 调用内核 `#GP` 保护接口 `rdmsr_carefully` 安全读取寄存器，并免 root 枚举本机 IOKit `IOPCIDevice`。
    - **本地 HTTP / Prometheus 导出接口**：通过 `--http-port 9738` 暴露 `/metrics`、`/json` 与 `/msr`。
- **完整命令行工具集**：随 `make cli` 一并编译全部 9 个 `x86_64` 工具：`pcm`、`pcm-power`、`pcm-memory`、`pcm-core`、`pcm-msr`、`pcm-pcicfg`、`pcm-latency`、`pcm-mmio`、`pcm-raw`。
- **逐核监控与菜单栏实时读数**：支持切换 P-Core / E-Core 逐核卡片视图，以及顶部菜单栏实时显示 `⚡ 功耗 · 频率 · 温度`。
- **PowerLog 兼容 CSV 导出**：支持一键录制并导出标准 CSV 日志。
- **自动双语切换**：根据系统语言自动切换 **简体中文（`zh-Hans`）** 与 **英文（`en`）**。
- **DMG 一体化安装包**：生成 `PCM-Power-Gadget-2.3.1-macOS14+.dmg` 与 `PCM-Power-Gadget-2.3.1-macOS12+.dmg`，均内置 `.app`、驱动 `PcmMsrDriver.kext`、采集服务与运维脚本。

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
make lib cli      # 编译 libPcmMsr.dylib、libpcm.a 及全部 9 个 CLI 工具（pcm / pcm-power / pcm-memory / pcm-core / pcm-msr / pcm-pcicfg / pcm-latency / pcm-mmio / pcm-raw）
make core         # 编译采集引擎 build/bin/pcm-gadget-core
make app          # 编译打包 build/PCM Power Gadget.app (macOS 14+, Swift Charts)
make app-macos12  # 编译打包 build/macos12/PCM Power Gadget.app (macOS 12+, SwiftUI Canvas)
make dmg          # 生成 build/PCM-Power-Gadget-2.3.1-macOS14+.dmg
make dmg-macos12  # 生成 build/PCM-Power-Gadget-2.3.1-macOS12+.dmg
```

## 安装与使用

### 1. GUI 桌面版（DMG）
1. 按你的系统版本选择对应安装包：
   - **macOS 14.0+（Sonoma / Sequoia / macOS 26）**：`PCM-Power-Gadget-2.3.1-macOS14+.dmg`
   - **macOS 12.0+（Monterey / Ventura ～ macOS 26）**：`PCM-Power-Gadget-2.3.1-macOS12+.dmg`
   打开 DMG，将 **PCM Power Gadget.app** 拖入 **Applications**。
2. 运行 **PCM Power Gadget**，点击右上角 **启动硬件采集** 并输入管理员密码，即可自动安装加载内置的 `PcmMsrDriver.kext` 并开始实时监控（默认采样间隔 `1000 ms`）。
3. 未加载驱动时也可以点击 **演示** 预览完整界面。

### 2. 命令行工具
```bash
sudo ./scripts/install-kext.sh
sudo ./build/bin/pcm 1
sudo ./build/bin/pcm-power
sudo ./build/bin/pcm-memory
sudo ./build/bin/pcm-gadget-core --interval 1000 --http-port 9738 --count 5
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
