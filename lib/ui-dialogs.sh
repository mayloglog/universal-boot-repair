#!/bin/bash
# Helper dialogs invoked by GTK panel buttons:
#   --scan      Scan other OS with os-prober
#   --help      Detailed options and warnings
#   --efi-list  Read-only BOOTICE-style browser of boot entries on an EFI partition
# Usage:
#   ui-dialogs.sh --scan|--help  [--ui auto|gtk|cli] [--lang <lang>]
#   ui-dialogs.sh --efi-list DEV_OR_DESC ... [--ui auto|gtk|cli] [--lang <lang>]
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
# shellcheck source=ui-helper.sh
source "$LIB_DIR/ui-helper.sh"
UBR_SCAN_STATE="${UBR_SCAN_STATE:-/tmp/boot-repair-scan-${UID}.state}"

ACTION=""
UI="auto"
EFI_CANDIDATES=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --scan) ACTION="scan"; shift ;;
        --help) ACTION="help"; shift ;;
        --efi-list)
            ACTION="efi-list"
            shift
            while [[ $# -gt 0 && "$1" != --* ]]; do
                EFI_CANDIDATES+=("$1")
                shift
            done
            ;;
        --ui)   UI="${2:-auto}"; shift 2 ;;
        --lang) shift 2 ;;
        *)      exit 1 ;;
    esac
done

# Legacy --ui yad/zenity are accepted as aliases for gtk.
USE_GTK=0
if [[ "$UI" != "cli" ]] && ui_can_gtk; then USE_GTK=1; fi

show_text() {
    local title="$1" text="$2"
    if (( USE_GTK )); then
        gd_info "$title" "$text" 760 480 "$(tr btn_close)" </dev/null || printf '%s\n' "$text"
    else
        printf '%s\n' "$text"
    fi
}

show_message() {
    local title="$1" text="$2"
    if (( USE_GTK )); then
        gd_info "$title" "$text" 560 320 "$(tr btn_close)" </dev/null || printf '%s\n' "$text"
    else
        printf '%s\n' "$text"
    fi
}

if [[ "$ACTION" == "help" ]]; then
    show_text "$(tr help_title)" "$(tr help_lines)"$'\n\n'"$(tr warning_disk_tool)"
    exit 0
fi

if [[ "$ACTION" == "scan" ]]; then
    if ! command -v os-prober >/dev/null 2>&1; then
        printf '0\n' > "$UBR_SCAN_STATE"
        show_message "$(tr scan_title)" "$(tr scan_no_prober)"
        exit 0
    fi
    local_out="$(os-prober 2>/dev/null || true)"
    count="$(printf '%s\n' "$local_out" | grep -c ':' || true)"
    printf '%s\n' "$count" > "$UBR_SCAN_STATE"
    if (( count > 0 )); then
        show_text "$(tr scan_popup_title)" "$(tr scan_found)"$'\n'"$local_out"
    else
        show_message "$(tr scan_title)" "$(tr scan_no_os)"
    fi
    exit 0
fi

# ---------- read-only EFI boot entry browser (BOOTICE-style) ----------
if [[ "$ACTION" == "efi-list" ]]; then
    # shellcheck source=partition-ui.sh
    source "$LIB_DIR/partition-ui.sh"
    scan_partitions >/dev/null 2>&1 || true
    efi_dev=""
    for cand in "${EFI_CANDIDATES[@]}"; do
        [[ -n "$cand" && "$cand" != "$(tr none_option)" ]] || continue
        resolved="$(_dev_from_desc "$cand" 2>/dev/null || true)"
        [[ -n "$resolved" ]] || resolved="$cand"
        [[ -b "$resolved" || -d "$resolved" ]] || continue
        if [[ -d "$resolved" ]]; then
            efi_dev="$resolved"
            break
        fi
        ft="$(lsblk -n -o FSTYPE "$resolved" 2>/dev/null || true)"
        case "$ft" in
            vfat|fat*|msdos) efi_dev="$resolved"; break ;;
        esac
    done
    if [[ -z "$efi_dev" ]]; then
        show_message "$(tr efi_title)" "$(trf efi_no_dev "${EFI_CANDIDATES[*]:-(none)}")"
        exit 0
    fi

    efi_tmp="$(mktemp -d /tmp/boot-repair-efi-view.XXXXXX)"
    cleanup_efi_view() { rm -rf "$efi_tmp"; }
    trap cleanup_efi_view EXIT

    if ! "$LIB_DIR/efi-scan.sh" "$efi_dev" "$efi_tmp/entries.tsv" "$efi_tmp/part.txt"; then
        show_message "$(tr efi_title)" "$(trf efi_scan_failed "$efi_dev")"
        exit 1
    fi

    declare -A PI=()
    while IFS='=' read -r k v; do
        [[ -n "$k" ]] && PI["$k"]="$v"
    done < "$efi_tmp/part.txt"

    TITLES=(); TYPES=(); FILES=(); MENUS=(); PATHS=(); GUIDS=(); NOTES=()
    while IFS=$'\t' read -r title type efifile menutitle syspath guid note; do
        [[ -n "$title" ]] || continue
        TITLES+=("$title"); TYPES+=("$type"); FILES+=("$efifile")
        MENUS+=("$menutitle"); PATHS+=("$syspath"); GUIDS+=("$guid"); NOTES+=("$note")
    done < "$efi_tmp/entries.tsv"

    part_summary="$(trf efi_part_summary \
        "${PI[DEV]:-?}" "${PI[SIZE]:-?}" "${PI[FSTYPE]:-?}" \
        "${PI[UUID]:-?}" "${PI[DISK_INFO]:-?}")"

    props_text() {
        local i="$1"
        printf '%s: %s\n' "$(tr efi_prop_device)" "${PI[DISK_INFO]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_partition)" "${PI[PART_INFO]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_devfile)" "${PI[DEV]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_guid)" "${GUIDS[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_title)" "${TITLES[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_file)" "${FILES[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_path)" "${PATHS[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_type)" "${TYPES[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_note)" "${NOTES[$i]:-?}"
    }

    if (( ${#TITLES[@]} == 0 )); then
        show_message "$(tr efi_title)" "$(trf efi_no_entries "$part_summary")"
        exit 0
    fi

    if (( USE_GTK )); then
        cols="$(tr efi_col_title)|$(tr efi_col_type)|$(tr efi_col_file)|$(tr efi_col_part)"
        labels="$(tr efi_prop_device)|$(tr efi_prop_partition)|$(tr efi_prop_devfile)|"\
"$(tr efi_prop_guid)|$(tr efi_prop_title)|$(tr efi_prop_file)|"\
"$(tr efi_prop_path)|$(tr efi_prop_type)|$(tr efi_prop_note)"
        {
            for ((i = 0; i < ${#TITLES[@]}; i++)); do
                printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                    "${TITLES[$i]}" "${TYPES[$i]}" "${FILES[$i]}" "${PI[PART_INFO]:-?}" \
                    "${PI[DISK_INFO]:-?}" "${PI[PART_INFO]:-?}" "${PI[DEV]:-?}" \
                    "${GUIDS[$i]:-?}" "${PATHS[$i]:-?}" "${NOTES[$i]:-?}"
            done
        } | gd_efi_browser "$(tr efi_title)" "$part_summary" "$cols" "$labels" \
            "$(tr efi_btn_props)" "$(tr efi_btn_back)" "$(tr btn_close)" || true
        exit 0
    fi

    details="$part_summary"
    for ((i = 0; i < ${#TITLES[@]}; i++)); do
        details+=$'\n\n'"[ $((i + 1)) ] ${TITLES[$i]}"$'\n'"$(props_text "$i")"
    done
    printf '%s\n' "$details"
    exit 0
fi

exit 1
