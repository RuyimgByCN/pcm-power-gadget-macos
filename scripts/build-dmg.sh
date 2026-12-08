#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
VERSION="${1:-2.0.1}"
APP_SRC="${2:-${BUILD_DIR}/PCM Power Gadget.app}"
DMG_OUT="${3:-${BUILD_DIR}/PCM-Power-Gadget-${VERSION}-macOS14+.dmg}"
STAGE_NAME="${4:-dmg-stage}"
COMPAT_NOTE="${5:-macOS 14.0+ (Sonoma - macOS 26)}"

STAGE_DIR="${BUILD_DIR}/obj/${STAGE_NAME}"

if [[ ! -d "${APP_SRC}" ]]; then
    echo "Error: ${APP_SRC} not found. Run 'make app' first." >&2
    exit 1
fi

rm -rf "${STAGE_DIR}" "${DMG_OUT}"
mkdir -p "${STAGE_DIR}"

# Copy .app preserving signatures, symlinks, and embedded KEXT/helpers
ditto "${APP_SRC}" "${STAGE_DIR}/PCM Power Gadget.app"

# Standard Applications drag-and-drop shortcut
ln -s /Applications "${STAGE_DIR}/Applications"

# Bilingual installation & usage README
cat > "${STAGE_DIR}/README.txt" <<EOF
PCM Power Gadget v${VERSION} (macOS x86_64) — Powered by Intel PCM
Compatibility / 兼容系统: ${COMPAT_NOTE}
======================================================================

[中文说明]
1. 安装：将 "PCM Power Gadget.app" 拖入 "Applications"（应用程序）文件夹。
2. 启动硬件采集：
   - 打开 "PCM Power Gadget.app"，点击右上角「启动硬件采集」，输入管理员密码即可自动安装并加载内嵌的 PcmMsrDriver.kext 驱动，随后开始实时监控。
   - 若系统安全策略要求允许系统扩展：请前往「系统设置 -> 隐私与安全性」点击允许（本驱动为本地自编译未签名 KEXT，需在 SIP 关闭 Kext Signing 环境下加载）。
3. 卸载驱动（可选）：
   sudo "/Applications/PCM Power Gadget.app/Contents/Resources/scripts/unload-kext.sh"

[English]
1. Install: Drag "PCM Power Gadget.app" into the "Applications" folder.
2. Start Hardware Monitoring:
   - Open "PCM Power Gadget.app", click "Start Hardware", and enter your administrator password to install/load the bundled PcmMsrDriver.kext and stream live Intel PCM counters.
   - Note: Because PcmMsrDriver.kext is a locally built unsigned KEXT, macOS requires Kext Signing to be disabled (SIP custom config) and/or approval in System Settings -> Privacy & Security.
3. Uninstall KEXT (optional):
   sudo "/Applications/PCM Power Gadget.app/Contents/Resources/scripts/unload-kext.sh"
EOF

echo "Creating compressed DMG: ${DMG_OUT}"
hdiutil create \
    -volname "PCM Power Gadget" \
    -srcfolder "${STAGE_DIR}" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "${DMG_OUT}"

echo "Verifying DMG..."
hdiutil verify "${DMG_OUT}"
ls -lh "${DMG_OUT}"
shasum -a 256 "${DMG_OUT}"
