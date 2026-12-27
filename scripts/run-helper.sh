#!/usr/bin/env bash
set -euo pipefail

ACTION="${1:-status}"
INTERVAL_MS="${2:-1000}"
HTTP_PORT="${3:-9738}"
PMU_PRESET="${4:-default}"

case "${PMU_PRESET}" in
    default|branch|cache_tlb|memory_retired) ;;
    *) PMU_PRESET="default" ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="${SCRIPT_DIR}/$(basename "${BASH_SOURCE[0]}")"
PID_FILE="/tmp/pcm-power-gadget.pid"
SOCK_PATH="/tmp/pcm-power-gadget.sock"
LOG_FILE="/tmp/pcm-power-gadget.log"
DAEMON_LABEL="com.pcm.powergadget.helper"
DAEMON_PLIST="/Library/LaunchDaemons/${DAEMON_LABEL}.plist"

if ! [[ "${INTERVAL_MS}" =~ ^[0-9]+$ ]]; then
    INTERVAL_MS=1000
fi

CORE_BIN=""
if [[ -x "${SCRIPT_DIR}/../../Helpers/pcm-gadget-core" ]]; then
    CORE_BIN="${SCRIPT_DIR}/../../Helpers/pcm-gadget-core"
elif [[ -x "${SCRIPT_DIR}/../build/bin/pcm-gadget-core" ]]; then
    CORE_BIN="${SCRIPT_DIR}/../build/bin/pcm-gadget-core"
fi

require_core() {
    if [[ -z "${CORE_BIN}" ]]; then
        echo "Error: pcm-gadget-core binary not found." >&2
        exit 1
    fi
}

stop_helper() {
    if [[ -f "${PID_FILE}" ]]; then
        local pid
        pid="$(cat "${PID_FILE}" 2>/dev/null || true)"
        if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
            kill -TERM "${pid}" 2>/dev/null || true
            for _ in {1..20}; do
                if ! kill -0 "${pid}" 2>/dev/null; then
                    break
                fi
                sleep 0.1
            done
            kill -KILL "${pid}" 2>/dev/null || true
        fi
        rm -f "${PID_FILE}"
    fi
    pkill -f "pcm-gadget-core.*--socket" 2>/dev/null || true
    rm -f "${SOCK_PATH}"
}

xml_escape() {
    local s="$1"
    s="${s//&/&amp;}"
    s="${s//</&lt;}"
    s="${s//>/&gt;}"
    printf '%s' "${s}"
}

# shortcut: no KeepAlive. boot exits after pcm-gadget-core daemonizes; KeepAlive would restart-loop. Switch if the core stays in the foreground.
render_plist() {
    local escaped
    escaped="$(xml_escape "${SCRIPT_PATH}")"
    cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${DAEMON_LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>${escaped}</string>
        <string>boot</string>
        <string>${INTERVAL_MS}</string>
        <string>${HTTP_PORT}</string>
        <string>${PMU_PRESET}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
EOF
}

require_root() {
    if [[ $EUID -ne 0 ]]; then
        echo "Error: '$1' requires root privileges (sudo)." >&2
        exit 1
    fi
}

case "${ACTION}" in
    start|boot)
        require_root "${ACTION}"
        require_core

        if ! "${CORE_BIN}" --check-driver >/dev/null 2>&1; then
            echo "PcmMsrDriver.kext not loaded, installing/loading now..."
            "${SCRIPT_DIR}/install-kext.sh"
        fi

        stop_helper

        "${CORE_BIN}" --daemon --interval "${INTERVAL_MS}" --socket "${SOCK_PATH}" \
            --http-port "${HTTP_PORT}" --pmu-preset "${PMU_PRESET}" \
            --pidfile "${PID_FILE}" --logfile "${LOG_FILE}"

        NEW_PID=""
        for _ in {1..30}; do
            if [[ -f "${PID_FILE}" ]]; then
                NEW_PID="$(cat "${PID_FILE}" 2>/dev/null || true)"
            fi
            if [[ -S "${SOCK_PATH}" ]]; then
                echo "pcm-gadget-core running (PID ${NEW_PID}, interval ${INTERVAL_MS}ms, socket ${SOCK_PATH})."
                exit 0
            fi
            if [[ -n "${NEW_PID}" ]] && ! kill -0 "${NEW_PID}" 2>/dev/null; then
                echo "pcm-gadget-core exited prematurely. Log:" >&2
                cat "${LOG_FILE}" >&2 || true
                exit 1
            fi
            sleep 0.1
        done

        echo "Timed out waiting for socket ${SOCK_PATH}. Log:" >&2
        cat "${LOG_FILE}" >&2 || true
        exit 1
        ;;
    stop)
        require_root stop
        stop_helper
        echo "pcm-gadget-core stopped."
        ;;
    install-daemon)
        require_root install-daemon
        render_plist > "${DAEMON_PLIST}"
        chown root:wheel "${DAEMON_PLIST}"
        chmod 644 "${DAEMON_PLIST}"
        launchctl bootout "system/${DAEMON_LABEL}" 2>/dev/null || true
        launchctl bootstrap system "${DAEMON_PLIST}"
        echo "Boot daemon installed (${DAEMON_PLIST})."
        ;;
    uninstall-daemon)
        require_root uninstall-daemon
        launchctl bootout "system/${DAEMON_LABEL}" 2>/dev/null || true
        rm -f "${DAEMON_PLIST}"
        stop_helper
        echo "Boot daemon removed."
        ;;
    render-plist)
        render_plist
        ;;
    status)
        require_core
        if "${CORE_BIN}" --check-driver >/dev/null 2>&1; then
            echo "Driver: loaded"
        else
            echo "Driver: not loaded"
        fi
        if [[ -S "${SOCK_PATH}" ]]; then
            echo "Helper socket: active (${SOCK_PATH})"
        else
            echo "Helper socket: inactive"
        fi
        ;;
    *)
        echo "Usage: $0 {start|boot|install-daemon|uninstall-daemon|render-plist|status} [interval_ms [http_port [pmu_preset]]]" >&2
        exit 2
        ;;
esac
