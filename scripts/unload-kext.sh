#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Error: unload-kext.sh must be run with sudo/root privileges." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -x "${SCRIPT_DIR}/run-helper.sh" ]]; then
    "${SCRIPT_DIR}/run-helper.sh" stop || true
fi

if kmutil showloaded --list-only -b com.intel.driver.PcmMsr 2>/dev/null | grep -q "com.intel.driver.PcmMsr"; then
    kmutil unload -b com.intel.driver.PcmMsr
fi

rm -rf /Library/Extensions/PcmMsrDriver.kext
echo "PcmMsrDriver.kext unloaded and removed from /Library/Extensions."
