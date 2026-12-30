#!/bin/bash
# Interactive GRUB menuentry detail editor for the yad/zenity fallback.
#
# Usage:
#   esp-entry-edit.sh <title> [--ui yad|zenity|cli] [--lang <lang>]
#
# Reads UBR_ESP_DEV from the environment so another disk's EFI menu can be
# edited. Uses grub-menu.sh detail / edit-entry; no native boot commands are
# bypassed.

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"

TITLE_IN="${1:-}"
UI="yad"
while (( $# > 0 )); do
    case "$1" in
        --ui)  UI="${2:-yad}"; shift 2 ;;
        --lang) shift 2 ;;
        *)     shift ;;
    esac
done

msg() {
    if [[ "$UI" == "yad" ]] && command -v yad >/dev/null 2>&1; then
        yad --info --title="$1" --text="$2" --width=560 \
            --button="$(tr btn_close):0" 2>/dev/null || true
    elif [[ "$UI" == "zenity" ]] && command -v zenity >/dev/null 2>&1; then
        zenity --info --title="$1" --text="$2" --width=560 2>/dev/null || true
    else
        printf '%s\n%s\n' "$1" "$2"
    fi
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
answer=""
rc=0
if [[ "$UI" == "yad" ]] && command -v yad >/dev/null 2>&1; then
    answer="$(yad --form --title="$(tr efi_grub_detail_title)" \
        --text="$info" --width=640 --height=480 --separator=$'\x1f' \
        --field="$(tr efi_grub_detail_name)": "${D[TITLE]:-}" \
        --field="$(tr efi_grub_detail_linux)": "${D[LINUX]:-}" \
        --field="$(tr efi_grub_detail_initrd)": "${D[INITRD]:-}" \
        --field="$(tr efi_grub_detail_extra)":TXT "${D[EXTRA]:-}" \
        --button="$(tr btn_cancel):1" --button="$(tr btn_ok):0" 2>/dev/null)" || rc=$?
elif [[ "$UI" == "zenity" ]] && command -v zenity >/dev/null 2>&1; then
    answer="$(zenity --forms --title="$(tr efi_grub_detail_title)" \
        --text="$info" --add-entry="$(tr efi_grub_detail_name)" \
        --add-entry="$(tr efi_grub_detail_linux)" \
        --add-entry="$(tr efi_grub_detail_initrd)" \
        --entry-text="${D[TITLE]:-}|${D[LINUX]:-}|${D[INITRD]:-}" 2>/dev/null)" || rc=$?
else
    printf '%s\n' "$info"
    printf '%s [%s]: ' "$(tr efi_grub_detail_name)" "${D[TITLE]:-}"
    read -r nt
    printf '%s [%s]: ' "$(tr efi_grub_detail_linux)" "${D[LINUX]:-}"
    read -r nl
    printf '%s [%s]: ' "$(tr efi_grub_detail_initrd)" "${D[INITRD]:-}"
    read -r ni
    answer="${nt:-${D[TITLE]:-}}"$'\x1f'"${nl:-${D[LINUX]:-}}"$'\x1f'"${ni:-${D[INITRD]:-}}"
fi
(( rc == 0 )) || exit 0

IFS=$'\x1f' read -r new_title new_linux new_initrd new_extra <<< "$answer"
new_title="${new_title:-${D[TITLE]:-}}"
D["OLD_TITLE"]="${D[TITLE]:-}"
D["TITLE"]="$new_title"
D["LINUX"]="${new_linux:-}"
D["INITRD"]="${new_initrd:-}"
[[ -z "${new_extra:-}" ]] || D["EXTRA"]="$new_extra"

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
