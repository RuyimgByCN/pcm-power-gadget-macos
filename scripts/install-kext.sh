#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Error: install-kext.sh must be run with sudo/root privileges." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Locate PcmMsrDriver.kext (either inside .app Resources or workspace build/)
if [[ -d "${SCRIPT_DIR}/../PcmMsrDriver.kext" ]]; then
    KEXT_SRC="${SCRIPT_DIR}/../PcmMsrDriver.kext"
elif [[ -d "${SCRIPT_DIR}/../build/PcmMsrDriver.kext" ]]; then
    KEXT_SRC="${SCRIPT_DIR}/../build/PcmMsrDriver.kext"
else
    echo "Error: PcmMsrDriver.kext not found." >&2
    exit 1
fi

DEST="/Library/Extensions/PcmMsrDriver.kext"

echo "Validating KEXT before installation: ${KEXT_SRC}"
kmutil print-diagnostics --arch x86_64 -z -p "${KEXT_SRC}" >/dev/null || true

if kmutil showloaded --list-only -b com.intel.driver.PcmMsr 2>/dev/null | grep -q "com.intel.driver.PcmMsr"; then
    echo "Unloading existing com.intel.driver.PcmMsr..."
    kmutil unload -b com.intel.driver.PcmMsr || true
fi

rm -rf "${DEST}"
cp -R "${KEXT_SRC}" "${DEST}"
chown -R root:wheel "${DEST}"
chmod -R 755 "${DEST}"

echo "Loading ${DEST}..."
if ! kmutil load -p "${DEST}"; then
    echo "kmutil load failed. If macOS requests approval, open System Settings -> Privacy & Security and allow the extension, then re-run." >&2
    exit 1
fi

echo "PcmMsrDriver.kext loaded successfully."
