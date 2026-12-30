#!/bin/bash
# Helper dialogs invoked by yad form buttons (Scan other OS / Detailed help).
# Usage:
#   ui-dialogs.sh --scan  --ui yad|zenity|cli
#   ui-dialogs.sh --help  --ui yad|zenity|cli
set -euo pipefail
LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_ORIG_ARGS=("$@")
for ((_i = 0; _i < ${#_ORIG_ARGS[@]}; _i++)); do
    if [[ "${_ORIG_ARGS[$_i]}" == "--lang" && -n "${_ORIG_ARGS[$((_i + 1))]:-}" ]]; then
        export BOOT_REPAIR_LANG="${_ORIG_ARGS[$((_i + 1))]}"
    fi
done
# shellcheck source=i18n.sh
source "$LIB_DIR/i18n.sh"

ACTION=""
UI="auto"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --scan) ACTION="scan"; shift ;;
        --help) ACTION="help"; shift ;;
        --ui)   UI="${2:-auto}"; shift 2 ;;
        --lang) shift 2 ;;
        *)      exit 1 ;;
    esac
done

if [[ "$UI" == auto ]]; then
    if [[ -n "${DISPLAY:-}" ]] && command -v yad >/dev/null 2>&1; then UI="yad"
    elif [[ -n "${DISPLAY:-}" ]] && command -v zenity >/dev/null 2>&1; then UI="zenity"
    else UI="cli"
    fi
fi

STATE_FILE="${UBR_SCAN_STATE:-/tmp/boot-repair-scan-${UID}.state}"

show_text() {
    local title="$1" text="$2" file
    file="$(mktemp)"
    printf '%s\n' "$text" > "$file"
    case "$UI" in
        yad)    yad --text-info --title="$title" --filename="$file" \
                    --width=760 --height=480 --button="$(tr btn_cancel):0" 2>/dev/null || true ;;
        zenity) zenity --text-info --title="$title" --filename="$file" \
                    --width=760 --height=480 2>/dev/null || true ;;
        *)      printf '%s\n' "$text" ;;
    esac
    rm -f "$file"
}

show_message() {
    local title="$1" text="$2"
    case "$UI" in
        yad)    yad --info --title="$title" --text="$text" --width=560 2>/dev/null || true ;;
        zenity) zenity --info --title="$title" --text="$text" --width=560 2>/dev/null || true ;;
        *)      printf '%s\n' "$text" ;;
    esac
}

if [[ "$ACTION" == "help" ]]; then
    show_text "$(tr help_title)" "$(tr help_lines)"$'\n\n'"$(tr warning_disk_tool)"
    exit 0
fi

if [[ "$ACTION" == "scan" ]]; then
    if ! command -v os-prober >/dev/null 2>&1; then
        printf '0\n' > "$STATE_FILE"
        show_message "$(tr scan_title)" "$(tr scan_no_prober)"
        exit 0
    fi
    local_out="$(os-prober 2>/dev/null || true)"
    count="$(printf '%s\n' "$local_out" | grep -c ':' || true)"
    printf '%s\n' "$count" > "$STATE_FILE"
    if (( count > 0 )); then
        show_text "$(tr scan_popup_title)" "$(tr scan_found)"$'\n'"$local_out"
    else
        show_message "$(tr scan_title)" "$(tr scan_no_os)"
    fi
    exit 0
fi

exit 1
