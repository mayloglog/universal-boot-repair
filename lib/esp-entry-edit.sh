#!/bin/bash
# Interactive GRUB menuentry detail editor (GTK3 dialog or plain CLI).
#
# Usage:
#   esp-entry-edit.sh <title> [--ui auto|gtk|cli] [--lang <lang>]
#
# Reads UBR_ESP_DEV from the environment so another disk's EFI menu can be
# edited. Uses grub-menu.sh detail / edit-entry; no native boot commands are
# bypassed.

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"
# shellcheck source=ui-helper.sh
source "$_LIB_DIR/ui-helper.sh"

TITLE_IN="${1:-}"
UI="auto"
while (( $# > 0 )); do
    case "$1" in
        --ui)  UI="${2:-auto}"; shift 2 ;;
        --lang) shift 2 ;;
        *)     shift ;;
    esac
done

msg() {
    if [[ "$UI" != "cli" ]] && gd_info "$1" "$2" 560 320 "$(tr btn_close)"; then
        return 0
    fi
    printf '%s\n%s\n' "$1" "$2"
}

[[ -n "$TITLE_IN" ]] || { msg "$(tr efi_grub_detail_title)" "$(tr efi_bm_no_selection)"; exit 1; }
raw="$("$_LIB_DIR/grub-menu.sh" detail "$TITLE_IN" 2>&1)" || {
    msg "$(tr efi_grub_detail_title)" "$(trf efi_grub_detail_failed "$raw")"
    exit 1
}

declare -A D=()
while IFS= read -r -d '' key && IFS= read -r -d '' val; do
    D["$key"]="$val"
done < <(printf '%s' "$raw")

info="$(trf efi_grub_detail_config "${D[CONFIG]:-?}" "${D[START]:-?}" "${D[END]:-?}")"
labels="$(tr efi_grub_detail_name)|$(tr efi_grub_detail_linux)|"\
"$(tr efi_grub_detail_initrd)|$(tr efi_grub_detail_extra)"
answer=""
rc=0
if [[ "$UI" != "cli" ]] && ui_can_gtk; then
    answer="$(printf '%s\n%s\n%s\n%s\n' "${D[TITLE]:-}" "${D[LINUX]:-}" \
        "${D[INITRD]:-}" "${D[EXTRA]:-}" | \
        gd_entry_edit "$(tr efi_grub_detail_title)" "$info" "$labels" \
        "$(tr btn_ok)" "$(tr btn_cancel)")" || rc=$?
else
    printf '%s\n' "$info"
    printf '%s [%s]: ' "$(tr efi_grub_detail_name)" "${D[TITLE]:-}"
    read -r nt || rc=1
    printf '%s [%s]: ' "$(tr efi_grub_detail_linux)" "${D[LINUX]:-}"
    read -r nl || rc=1
    printf '%s [%s]: ' "$(tr efi_grub_detail_initrd)" "${D[INITRD]:-}"
    read -r ni || rc=1
    extra_esc="${D[EXTRA]:-}"
    extra_esc="${extra_esc//$'\n'/\\n}"
    answer="${nt:-${D[TITLE]:-}}"$'\x1f'"${nl:-${D[LINUX]:-}}"$'\x1f'"${ni:-${D[INITRD]:-}}"$'\x1f'"$extra_esc"
fi
(( rc == 0 )) || exit 0

IFS=$'\x1f' read -r new_title new_linux new_initrd new_extra <<< "$answer"
new_title="${new_title:-${D[TITLE]:-}}"
new_extra="${new_extra//\\n/$'\n'}"
D["OLD_TITLE"]="${D[TITLE]:-}"
D["TITLE"]="$new_title"
D["LINUX"]="$new_linux"
D["INITRD"]="$new_initrd"
[[ -z "$new_extra" ]] || D["EXTRA"]="$new_extra"

tmp="$(mktemp /tmp/boot-repair-entry.XXXXXX)"
for key in "${!D[@]}"; do
    printf '%s\0%s\0' "$key" "${D[$key]}" >> "$tmp"
done
out="$("$_LIB_DIR/grub-menu.sh" edit-entry "$tmp" 2>&1)" || rc=$?
rm -f "$tmp"
if (( rc == 0 )); then
    msg "$(tr efi_grub_detail_title)" "$(trf efi_grub_detail_saved "$new_title")"
else
    msg "$(tr efi_grub_detail_title)" "$(trf efi_grub_detail_failed "$out")"
fi
