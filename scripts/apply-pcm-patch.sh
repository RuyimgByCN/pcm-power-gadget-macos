#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
PCM_DIR="${ROOT_DIR}/pcm"
PATCH_FILE="${ROOT_DIR}/patches/pcm-macos-port.patch"

if [[ ! -f "${PCM_DIR}/src/cpucounters.cpp" ]]; then
    echo "Error: pcm submodule is not initialized. Run: git submodule update --init --recursive" >&2
    exit 1
fi

if [[ ! -f "${PATCH_FILE}" ]]; then
    echo "Error: Patch file not found: ${PATCH_FILE}" >&2
    exit 1
fi

if git -C "${PCM_DIR}" apply --reverse --check "${PATCH_FILE}" >/dev/null 2>&1; then
    echo "PCM macOS patch already applied."
    exit 0
fi

if ! git -C "${PCM_DIR}" apply --check "${PATCH_FILE}" >/dev/null 2>&1; then
    echo "Error: ${PATCH_FILE} does not apply cleanly to ${PCM_DIR}." >&2
    echo "Ensure ${PCM_DIR} is at upstream commit 8574a1f (git -C pcm reset --hard 8574a1f && git -C pcm clean -fd)." >&2
    exit 1
fi

git -C "${PCM_DIR}" apply "${PATCH_FILE}"
echo "Applied PCM macOS port patch cleanly."
