#!/bin/bash
# UEFI firmware boot entry manager and host GRUB menu updater.
#
# All operations call native commands only:
#   efibootmgr -o <BootOrder>   (apply staged boot order)
#   efibootmgr -t <seconds>     (apply staged firmware boot menu timeout)
#   update-grub / grub2-mkconfig / grub-mkconfig (rebuild host GRUB menu)
#
# Up/down/default/timeout/delete are staged first; `commit` writes them to
# NVRAM when the user clicks "Update GRUB/EFI". `discard` drops staged changes
# (Cancel) so staged deletions are restored.
#
# Usage:
#   efi-bootmgr.sh list
#   efi-bootmgr.sh stage-move <BootXXXX> <-1|1>
#   efi-bootmgr.sh stage-default <BootXXXX>
#   efi-bootmgr.sh stage-timeout <seconds>
#   efi-bootmgr.sh stage-delete <BootXXXX>   (toggle: delete / restore)
#   efi-bootmgr.sh pending
#   efi-bootmgr.sh commit [--backup-dir DIR]
#   efi-bootmgr.sh discard
#   efi-bootmgr.sh move <BootXXXX> <-1|1>
#   efi-bootmgr.sh default <BootXXXX>
#   efi-bootmgr.sh timeout <seconds>
#   efi-bootmgr.sh update-grub
#
# Output of `list` is TSV: bootnum \t title \t active(0|1) \t device_path \t pending_delete(0|1)
# Entries are ordered by effective (staged or firmware) BootOrder first,
# then remaining Boot#### entries.

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"

STATE_FILE="${UBR_BM_STATE:-/tmp/boot-repair-bm-${UID}.state}"
ORDER=()
BOOT_NUMS=()
BOOT_TITLES=()
BOOT_ACTIVE=()
BOOT_PATHS=()
PENDING_ORDER=""
PENDING_TIMEOUT=""
PENDING_DELETE=""

fail() { printf '%s\n' "$*" >&2; exit 1; }

require_efi() {
    [[ -d /sys/firmware/efi ]] || fail "$(tr efi_bm_not_efi)"
    command -v efibootmgr >/dev/null 2>&1 || fail "$(tr efi_bm_no_tool)"
}

add_boot_entry() {
    local line="$1" num="$2" active="" rest title path
    if [[ "$line" =~ ^Boot[0-9A-Fa-f]{4}(\*?)[[:space:]]+(.*)$ ]]; then
        active="${BASH_REMATCH[1]}"
        rest="${BASH_REMATCH[2]}"
    else
        rest="${line#*[[:space:]]}"
    fi
    title="${rest%%$'\t'*}"
    title="${title%"${title##*[![:space:]]}"}"
    path="${rest#*$'\t'}"
    [[ "$path" == "$rest" ]] && path=""
    path="${path//$'\t'/ }"
    BOOT_NUMS+=("$num")
    BOOT_TITLES+=("$title")
    BOOT_ACTIVE+=("$([[ -n "$active" ]] && printf 1 || printf 0)")
    BOOT_PATHS+=("$path")
}

parse_bootmgr() {
    local out line order num
    local -A seen=()
    out="$(efibootmgr -v 2>/dev/null)" || fail "$(tr efi_bm_read_failed)"
    ORDER=()
    BOOT_NUMS=(); BOOT_TITLES=(); BOOT_ACTIVE=(); BOOT_PATHS=()
    while IFS= read -r line; do
        if [[ "$line" == BootOrder:* ]]; then
            order="${line#BootOrder:}"
            IFS=',' read -r -a ORDER <<< "${order// /}"
            local j
            for ((j = 0; j < ${#ORDER[@]}; j++)); do
                [[ "${ORDER[$j]}" == Boot* ]] || ORDER[$j]="Boot${ORDER[$j]}"
            done
            break
        fi
    done <<< "$out"

    for num in "${ORDER[@]}"; do
        [[ -n "$num" ]] || continue
        while IFS= read -r line; do
            [[ "$line" =~ ^${num}\*?[[:space:]] ]] || continue
            add_boot_entry "$line" "$num"
            seen["$num"]=1
            break
        done <<< "$out"
    done

    while IFS= read -r line; do
        [[ "$line" =~ ^(Boot[0-9A-Fa-f]{4})\*?[[:space:]] ]] || continue
        num="${BASH_REMATCH[1]}"
        [[ -n "${seen[$num]:-}" ]] && continue
        add_boot_entry "$line" "$num"
    done <<< "$out"
}

_pending_load() {
    PENDING_ORDER=""
    PENDING_TIMEOUT=""
    PENDING_DELETE=""
    [[ -f "$STATE_FILE" ]] || return 0
    local k v
    while IFS='=' read -r k v; do
        case "$k" in
            ORDER)   PENDING_ORDER="$v" ;;
            TIMEOUT) PENDING_TIMEOUT="$v" ;;
            DELETE)  PENDING_DELETE="$v" ;;
        esac
    done < "$STATE_FILE"
}

_pending_save() {
    {
        [[ -n "$PENDING_ORDER" ]]   && printf 'ORDER=%s\n' "$PENDING_ORDER"
        [[ -n "$PENDING_TIMEOUT" ]] && printf 'TIMEOUT=%s\n' "$PENDING_TIMEOUT"
        [[ -n "$PENDING_DELETE" ]]  && printf 'DELETE=%s\n' "$PENDING_DELETE"
    } > "$STATE_FILE"
    return 0
}

_is_deleted() {
    local n="$1" item
    [[ "$n" == Boot* ]] || n="Boot$n"
    [[ -n "$PENDING_DELETE" ]] || return 1
    local -a del=()
    IFS=',' read -r -a del <<< "$PENDING_DELETE"
    for item in "${del[@]}"; do
        [[ "$item" == "$n" ]] && return 0
    done
    return 1
}

_filter_order() {
    local -a kept=() item
    for item in "${ORDER[@]}"; do
        _is_deleted "$item" || kept+=("$item")
    done
    ORDER=("${kept[@]}")
}

_normalize_order() {
    local raw="$1" item
    ORDER=()
    IFS=',' read -r -a _tmp_order <<< "${raw// /}"
    for item in "${_tmp_order[@]}"; do
        [[ -n "$item" ]] || continue
        [[ "$item" == Boot* ]] || item="Boot$item"
        ORDER+=("$item")
    done
}

_effective_order() {
    _pending_load
    if [[ -n "$PENDING_ORDER" ]]; then
        _normalize_order "$PENDING_ORDER"
        _filter_order
    else
        parse_bootmgr
        _filter_order
    fi
}

cmd_list() {
    local i
    _pending_load
    local -A rec=()
    for ((i = 0; i < ${#BOOT_NUMS[@]}; i++)); do
        rec["${BOOT_NUMS[$i]}"]="${BOOT_TITLES[$i]}"$'\t'"${BOOT_ACTIVE[$i]}"$'\t'"${BOOT_PATHS[$i]}"
    done
    local -a display=() num
    if [[ -n "$PENDING_ORDER" ]]; then
        _normalize_order "$PENDING_ORDER"
        display=("${ORDER[@]}")
    else
        display=("${ORDER[@]}")
    fi
    local -a rows=()
    for num in "${display[@]}"; do
        [[ -n "${rec[$num]:-}" ]] || continue
        local flag=0
        if _is_deleted "$num"; then flag=1; fi
        rows+=("${num}"$'\t'"${rec[$num]}"$'\t'"${flag}")
        unset 'rec[$num]'
    done
    for num in "${BOOT_NUMS[@]}"; do
        [[ -n "${rec[$num]:-}" ]] || continue
        local flag=0
        if _is_deleted "$num"; then flag=1; fi
        rows+=("${num}"$'\t'"${rec[$num]}"$'\t'"${flag}")
        unset 'rec[$num]'
    done
    (( ${#rows[@]} == 0 )) || printf '%s\n' "${rows[@]}"
}

_order_str() {
    local item out=""
    for item in "$@"; do
        out="${out:+${out},}${item#Boot}"
    done
    printf '%s' "$out"
}

_efibootmgr_set_order() {
    local order_str
    order_str="$(_order_str "$@")"
    [[ -n "$order_str" ]] || fail "$(tr efi_bm_write_failed)"
    efibootmgr -o "$order_str" >/dev/null 2>&1 || fail "$(tr efi_bm_write_failed)"
}

_compute_move() {
    local num="$1" delta="$2" idx=-1 new_idx i
    local -a removed=() final=()
    [[ "$num" == Boot* ]] || num="Boot$num"
    [[ "$delta" == "-1" || "$delta" == "1" ]] || fail "$(tr efi_bm_boundary)"
    for ((i = 0; i < ${#ORDER[@]}; i++)); do
        [[ "${ORDER[$i]}" == "$num" ]] && { idx=$i; break; }
    done
    (( idx >= 0 )) || fail "$(trf efi_bm_not_in_order "$num")"
    new_idx=$((idx + delta))
    (( new_idx >= 0 && new_idx < ${#ORDER[@]} )) || fail "$(tr efi_bm_boundary)"
    for ((i = 0; i < ${#ORDER[@]}; i++)); do
        (( i == idx )) && continue
        removed+=("${ORDER[$i]}")
    done
    for ((i = 0; i < ${#removed[@]}; i++)); do
        (( i == new_idx )) && final+=("$num")
        final+=("${removed[$i]}")
    done
    (( ${#final[@]} == ${#removed[@]} )) && final+=("$num")
    printf '%s\n' "${final[@]}"
}

_compute_default() {
    local num="$1" item found=0
    local -a rest=()
    [[ "$num" == Boot* ]] || num="Boot$num"
    for item in "${ORDER[@]}"; do
        if [[ "$item" == "$num" ]]; then
            found=1
        else
            rest+=("$item")
        fi
    done
    (( found )) || fail "$(trf efi_bm_not_in_order "$num")"
    printf '%s\n' "$num" "${rest[@]}"
}

cmd_move() {
    require_efi
    parse_bootmgr
    local out
    out="$(_compute_move "${1:-}" "${2:-}")" || exit 1
    local -a final=()
    mapfile -t final <<< "$out"
    _efibootmgr_set_order "${final[@]}"
}

cmd_default() {
    require_efi
    parse_bootmgr
    local out
    out="$(_compute_default "${1:-}")" || exit 1
    local -a final=()
    mapfile -t final <<< "$out"
    _efibootmgr_set_order "${final[@]}"
}

cmd_timeout() {
    local sec="${1:-}"
    require_efi
    [[ "$sec" =~ ^[0-9]+$ ]] && (( sec <= 65535 )) || \
        fail "$(trf efi_bm_bad_timeout "$sec")"
    efibootmgr -t "$sec" >/dev/null 2>&1 || fail "$(tr efi_bm_write_failed)"
}

cmd_stage_move() {
    require_efi
    parse_bootmgr
    _effective_order
    local out
    out="$(_compute_move "${1:-}" "${2:-}")" || exit 1
    local -a final=()
    mapfile -t final <<< "$out"
    PENDING_ORDER="$(_order_str "${final[@]}")"
    _pending_save
    printf '%s\n' "$(trf efi_bm_staged_order "$PENDING_ORDER")"
}

cmd_stage_default() {
    require_efi
    parse_bootmgr
    _effective_order
    local out
    out="$(_compute_default "${1:-}")" || exit 1
    local -a final=()
    mapfile -t final <<< "$out"
    PENDING_ORDER="$(_order_str "${final[@]}")"
    _pending_save
    printf '%s\n' "$(trf efi_bm_staged_order "$PENDING_ORDER")"
}

cmd_stage_timeout() {
    local sec="${1:-}"
    require_efi
    [[ "$sec" =~ ^[0-9]+$ ]] && (( sec <= 65535 )) || \
        fail "$(trf efi_bm_bad_timeout "$sec")"
    _pending_load
    PENDING_TIMEOUT="$sec"
    _pending_save
    printf '%s\n' "$(trf efi_bm_staged_timeout "$sec")"
}

cmd_stage_delete() {
    local num="${1:-}" found=0 i
    [[ "$num" == Boot* ]] || num="Boot$num"
    require_efi
    parse_bootmgr
    for ((i = 0; i < ${#BOOT_NUMS[@]}; i++)); do
        [[ "${BOOT_NUMS[$i]}" == "$num" ]] && { found=1; break; }
    done
    (( found )) || fail "$(trf efi_bm_not_in_order "$num")"
    _pending_load
    if [[ -z "$PENDING_ORDER" ]]; then
        PENDING_ORDER="$(_order_str "${ORDER[@]}")"
    fi
    local -a del=() kept=() item
    [[ -n "$PENDING_DELETE" ]] && IFS=',' read -r -a del <<< "$PENDING_DELETE"
    local restoring=0
    for item in "${del[@]}"; do
        if [[ "$item" == "$num" ]]; then
            restoring=1
        else
            kept+=("$item")
        fi
    done
    if (( restoring )); then
        PENDING_DELETE="$(IFS=,; printf '%s' "${kept[*]:-}")"
        _pending_save
        printf '%s\n' "$(trf efi_bm_restored "$num")"
    else
        kept+=("$num")
        PENDING_DELETE="$(IFS=,; printf '%s' "${kept[*]}")"
        _pending_save
        printf '%s\n' "$(trf efi_bm_staged_delete "$num")"
    fi
}

cmd_pending() {
    _pending_load
    printf 'ORDER=%s\nTIMEOUT=%s\nDELETE=%s\n' \
        "$PENDING_ORDER" "$PENDING_TIMEOUT" "$PENDING_DELETE"
}

cmd_discard() {
    rm -f "$STATE_FILE"
    printf '%s\n' "$(tr efi_bm_no_pending)"
}

cmd_commit() {
    local disable_backup_dir="${1:-}"
    require_efi
    _pending_load
    local out=""
    local -a final_order=() del=()
    if [[ -n "$PENDING_ORDER" ]]; then
        _normalize_order "$PENDING_ORDER"
    else
        parse_bootmgr
    fi
    final_order=("${ORDER[@]}")
    [[ -n "$PENDING_DELETE" ]] && IFS=',' read -r -a del <<< "$PENDING_DELETE"
    if (( ${#del[@]} > 0 )) && [[ -n "$disable_backup_dir" ]]; then
        local -a disable_args=("--backup-dir" "$disable_backup_dir")
        local num
        for num in "${del[@]}"; do
            disable_args+=("--bootnum" "$num")
        done
        local disable_out
        disable_out="$("$_LIB_DIR/efi-disable.sh" "${disable_args[@]}" 2>&1)" || \
            fail "$(trf efi_bm_disable_esp_failed "$disable_out")"
        out+="$disable_out"$'\n'
    fi
    if (( ${#del[@]} > 0 )); then
        local num
        for num in "${del[@]}"; do
            efibootmgr -b "${num#Boot}" -B >/dev/null 2>&1 || \
                fail "$(trf efi_bm_delete_failed "$num")"
            out+="$(trf efi_bm_deleted "$num")"$'\n'
        done
        ORDER=()
        for num in "${final_order[@]}"; do
            local skip=0 item
            for item in "${del[@]}"; do
                [[ "$num" == "$item" ]] && { skip=1; break; }
            done
            (( skip )) || ORDER+=("$num")
        done
    else
        ORDER=("${final_order[@]}")
    fi
    if [[ -n "$PENDING_ORDER" || -n "$PENDING_DELETE" ]]; then
        (( ${#ORDER[@]} > 0 )) || fail "$(tr efi_bm_no_delete)"
        _efibootmgr_set_order "${ORDER[@]}"
        out+="$(trf efi_bm_committed_order "$(_order_str "${ORDER[@]}")")"$'\n'
    fi
    if [[ -n "$PENDING_TIMEOUT" ]]; then
        efibootmgr -t "$PENDING_TIMEOUT" >/dev/null 2>&1 || fail "$(tr efi_bm_write_failed)"
        out+="$(trf efi_bm_committed_timeout "$PENDING_TIMEOUT")"$'\n'
    fi
    rm -f "$STATE_FILE"
    [[ -n "$out" ]] || out="$(tr efi_bm_no_pending)"$'\n'
    printf '%s' "$out"
}

cmd_update_grub() {
    local cfg="/boot/grub/grub.cfg"
    local cand
    for cand in /boot/grub2/grub.cfg /boot/grub/grub.cfg; do
        [[ -f "$cand" ]] && { cfg="$cand"; break; }
    done
    if command -v update-grub >/dev/null 2>&1; then
        update-grub
    elif command -v grub2-mkconfig >/dev/null 2>&1; then
        grub2-mkconfig -o "$cfg"
    elif command -v grub-mkconfig >/dev/null 2>&1; then
        grub-mkconfig -o "$cfg"
    else
        fail "$(tr efi_bm_no_grub)"
    fi
    sync
}

case "${1:-}" in
    list)          require_efi; parse_bootmgr; cmd_list ;;
    stage-move)    cmd_stage_move "${2:-}" "${3:-}" ;;
    stage-default) cmd_stage_default "${2:-}" ;;
    stage-timeout) cmd_stage_timeout "${2:-}" ;;
    stage-delete)  cmd_stage_delete "${2:-}" ;;
    pending)       cmd_pending ;;
    commit)
        if [[ "${2:-}" == "--backup-dir" ]]; then
            cmd_commit "${3:-}"
        else
            cmd_commit ""
        fi
        ;;
    discard)       cmd_discard ;;
    move)          cmd_move "${2:-}" "${3:-}" ;;
    default)       cmd_default "${2:-}" ;;
    timeout)       cmd_timeout "${2:-}" ;;
    update-grub)   cmd_update_grub ;;
    *)             exit 1 ;;
esac
