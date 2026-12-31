#!/bin/bash
# Host GRUB menu manager for the left pane's GRUB view.
#
# Up / down / default / timeout / delete are staged first; `commit` applies
# them to /etc/default/grub (GRUB_DEFAULT, GRUB_TIMEOUT), rebuilds the menu
# with the native update-grub / grub2-mkconfig / grub-mkconfig command, and
# reorders / removes the top-level menuentry/submenu blocks of grub.cfg.
# `discard` drops staged changes (Cancel), restoring staged deletions.
# Titles (not numeric indices) are used as stable identifiers so that a
# reorder never leaves the default entry pointing at the wrong item.
#
# Usage:
#   grub-menu.sh list                       # plain titles (compatible)
#   grub-menu.sh list-tsv                   # title \t default(0|1) \t pending_delete(0|1)
#   grub-menu.sh current-timeout            # current GRUB_TIMEOUT
#   grub-menu.sh current-hidden             # current menu visibility (0|1)
#   grub-menu.sh stage-hidden <0|1>         # stage hide/show GRUB menu
#   grub-menu.sh stage-move <title> <-1|1>
#   grub-menu.sh stage-default <title>
#   grub-menu.sh stage-timeout <seconds>
#   grub-menu.sh stage-delete <title>       (toggle: delete / restore)
#   grub-menu.sh pending
#   grub-menu.sh commit
#   grub-menu.sh discard
#   grub-menu.sh update-grub                # rebuild only (native command)
#   grub-menu.sh detail <title>             # NUL-delimited editable entry details
#   grub-menu.sh edit-entry <details-file>  # save edited entry back to grub.cfg
#
# Set UBR_ESP_DEV=<esp block device> to operate on another disk's EFI System
# Partition instead of the running system. The ESP's grub.cfg stub is followed
# to the target root's /boot/grub/grub.cfg when needed.
#
# State files:
#   $UBR_GRUB_STATE        staged changes  (default /tmp/boot-repair-grub-$UID.state)
#   $UBR_GRUB_SAVED_STATE  committed state (default /etc/boot-repair-grub.state)

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"
# shellcheck disable=SC1091
source "$_LIB_DIR/esp-target.sh"

UNIT=$'\x1f'
UBR_ESP_DEV="${UBR_ESP_DEV:-}"
ESP_MODE="ro"
STATE_FILE=""
SAVED_STATE=""
GRUB_DEFAULTS="/etc/default/grub"

if [[ -n "$UBR_ESP_DEV" ]]; then
    _ESP_TAG="$(basename "$UBR_ESP_DEV")"
    STATE_FILE="${UBR_GRUB_STATE:-/tmp/boot-repair-grub-${_ESP_TAG}-${UID}.state}"
    SAVED_STATE="${UBR_GRUB_SAVED_STATE:-/tmp/boot-repair-grub-${_ESP_TAG}-saved.state}"
fi
STATE_FILE="${STATE_FILE:-${UBR_GRUB_STATE:-/tmp/boot-repair-grub-${UID}.state}}"
SAVED_STATE="${SAVED_STATE:-${UBR_GRUB_SAVED_STATE:-/etc/boot-repair-grub.state}}"

trap 'esp_cleanup' EXIT

GRUB_CFG=""
CURRENT_TITLES=()
EFFECTIVE_TITLES=()
PENDING_ORDER=""
PENDING_DEFAULT=""
PENDING_TIMEOUT=""
PENDING_DELETE=""
PENDING_HIDDEN=""
SAVED_ORDER=""
SAVED_DEFAULT=""
SAVED_TIMEOUT=""
SAVED_DELETE=""
SAVED_HIDDEN=""

fail() { printf '%s\n' "$*" >&2; exit 1; }

find_grub_cfg() {
    local cand
    if [[ -n "$UBR_ESP_DEV" ]]; then
        if esp_resolve_grub "$UBR_ESP_DEV" "$ESP_MODE"; then
            if [[ -n "$ROOT_DIR" && -w "$ROOT_DIR/etc" ]]; then
                SAVED_STATE="$ROOT_DIR/etc/boot-repair-grub.state"
            fi
            return 0
        fi
        fail "$(tr efi_grub_no_cfg)"
    fi
    GRUB_DEFAULTS="/etc/default/grub"
    for cand in \
        /boot/grub2/grub.cfg \
        /boot/grub/grub.cfg \
        /boot/efi/EFI/ubuntu/grub.cfg \
        /boot/efi/EFI/debian/grub.cfg \
        /boot/efi/EFI/fedora/grub.cfg \
        /boot/efi/EFI/arch/grub.cfg \
        /boot/efi/EFI/Manjaro/grub.cfg
    do
        [[ -f "$cand" ]] && { GRUB_CFG="$cand"; return 0; }
    done
    fail "$(tr efi_grub_no_cfg)"
}

# Emit "start_line\tend_line\ttitle" for each top-level menuentry/submenu block.
_parse_blocks_awk() {
    awk '
        !in_block && /^(menuentry|submenu)[[:space:]]+/ {
            in_block = 1; depth = 0; start = NR; title = ""
            rest = $0
            sub(/^[[:space:]]*(menuentry|submenu)[[:space:]]+/, "", rest)
            q = substr(rest, 1, 1)
            if (q == "\"" || q == sprintf("%c", 39)) {
                r = substr(rest, 2)
                e = index(r, q)
                if (e > 0) title = substr(r, 1, e - 1)
            }
        }
        in_block {
            n = length($0); sq = 0; dq = 0
            for (i = 1; i <= n; i++) {
                c = substr($0, i, 1)
                if (c == sprintf("%c", 39) && !dq) sq = !sq
                else if (c == "\"" && !sq) dq = !dq
                else if (!sq && !dq) {
                    if (c == "{") depth++
                    else if (c == "}") depth--
                }
            }
            if (depth <= 0) {
                printf "%d\t%d\t%s\n", start, NR, title
                in_block = 0
            }
        }
    ' "$GRUB_CFG" 2>/dev/null || true
}

# Populate CURRENT_TITLES and the global line/unit arrays for $GRUB_CFG.
CFG_LINES=()
UNIT_START=()
UNIT_END=()
UNIT_TITLE=()
load_cfg_blocks() {
    find_grub_cfg
    CFG_LINES=()
    UNIT_START=()
    UNIT_END=()
    UNIT_TITLE=()
    CURRENT_TITLES=()
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        CFG_LINES+=("$line")
    done < "$GRUB_CFG"

    local s e title us ue prev_end=0
    while IFS=$'\t' read -r s e title; do
        [[ -n "$s" && "$title" != "" ]] || continue
        us="$s"; ue="$e"
        # Absorb a single-line top-level `if [ ... ]; then` / `fi` wrapper so
        # moving a block never breaks its conditional (e.g. 30_os-prober).
        if (( s > 1 && e < ${#CFG_LINES[@]} )); then
            if [[ "${CFG_LINES[$((s - 2))]}" =~ ^if[[:space:]] && \
                  "${CFG_LINES[$((e))]}" =~ ^fi[[:space:]]*$ ]]; then
                if (( s - 1 > prev_end )); then
                    us=$((s - 1))
                    ue=$((e + 1))
                fi
            fi
        fi
        UNIT_START+=("$us")
        UNIT_END+=("$ue")
        UNIT_TITLE+=("$title")
        CURRENT_TITLES+=("$title")
        prev_end="$ue"
    done < <(_parse_blocks_awk)
}

_state_load() {
    local file="$1" prefix="$2" k v
    case "$prefix" in
        PENDING) PENDING_ORDER=""; PENDING_DEFAULT=""; PENDING_TIMEOUT=""; PENDING_DELETE=""; PENDING_HIDDEN="" ;;
        SAVED)   SAVED_ORDER=""; SAVED_DEFAULT=""; SAVED_TIMEOUT=""; SAVED_DELETE=""; SAVED_HIDDEN="" ;;
    esac
    [[ -f "$file" ]] || return 0
    while IFS='=' read -r k v; do
        case "$k" in
            ORDER)
                if [[ "$prefix" == PENDING ]]; then PENDING_ORDER="$v"; else SAVED_ORDER="$v"; fi ;;
            DEFAULT)
                if [[ "$prefix" == PENDING ]]; then PENDING_DEFAULT="$v"; else SAVED_DEFAULT="$v"; fi ;;
            TIMEOUT)
                if [[ "$prefix" == PENDING ]]; then PENDING_TIMEOUT="$v"; else SAVED_TIMEOUT="$v"; fi ;;
            DELETE)
                if [[ "$prefix" == PENDING ]]; then PENDING_DELETE="$v"; else SAVED_DELETE="$v"; fi ;;
            HIDDEN)
                if [[ "$prefix" == PENDING ]]; then PENDING_HIDDEN="$v"; else SAVED_HIDDEN="$v"; fi ;;
        esac
    done < "$file"
}

_state_save() {
    local file="$1" order="$2" def="$3" timeout="$4" delete="${5:-}" hidden="${6:-}"
    {
        [[ -n "$order" ]]   && printf 'ORDER=%s\n' "$order"
        [[ -n "$def" ]]     && printf 'DEFAULT=%s\n' "$def"
        [[ -n "$timeout" ]] && printf 'TIMEOUT=%s\n' "$timeout"
        [[ -n "$delete" ]]  && printf 'DELETE=%s\n' "$delete"
        [[ -n "$hidden" ]]  && printf 'HIDDEN=%s\n' "$hidden"
    } > "$file"
    return 0
}

_join_titles() {
    local IFS="$UNIT"
    printf '%s' "$*"
}

_split_titles() {
    local raw="$1" IFS="$UNIT"
    EFFECTIVE_TITLES=()
    [[ -n "$raw" ]] || return 0
    read -r -a EFFECTIVE_TITLES <<< "$raw"
}

_combine_units() {
    local -a a=() b=() IFS="$UNIT"
    [[ -n "$1" ]] && read -r -a a <<< "$1"
    [[ -n "$2" ]] && read -r -a b <<< "$2"
    _join_titles "${a[@]}" "${b[@]}"
}

DELETED_TITLES=""
_is_title_deleted() {
    local t="$1" item
    [[ -n "$DELETED_TITLES" ]] || return 1
    local -a arr=() IFS="$UNIT"
    read -r -a arr <<< "$DELETED_TITLES"
    for item in "${arr[@]}"; do
        [[ "$item" == "$t" ]] && return 0
    done
    return 1
}

# Current default title from /etc/default/grub (numeric index, saved or title).
_current_default_title() {
    local val="" idx env_entry
    if [[ -n "$GRUB_DEFAULTS" && -f "$GRUB_DEFAULTS" ]]; then
        val="$(sed -n 's/^[[:space:]]*GRUB_DEFAULT=//p' "$GRUB_DEFAULTS" | tail -1 | command tr -d '"\047 ')"
    elif [[ -n "$GRUB_CFG" ]]; then
        val="$(sed -n 's/^[[:space:]]*set default=//p' "$GRUB_CFG" | tail -1 | command tr -d '"\047 ')"
    fi
    if [[ "$val" =~ ^[0-9]+$ ]]; then
        idx="$val"
        (( idx >= 0 && idx < ${#CURRENT_TITLES[@]} )) || idx=0
        printf '%s' "${CURRENT_TITLES[$idx]:-}"
        return 0
    fi
    if [[ -n "$val" && "$val" != "saved" ]]; then
        for t in "${CURRENT_TITLES[@]}"; do
            [[ "$t" == "$val" ]] && { printf '%s' "$t"; return 0; }
        done
    fi
    local env_file="${GRUB_ENV:-/boot/grub/grubenv}"
    if [[ -f "$env_file" ]]; then
        env_entry="$(sed -n 's/^saved_entry=//p' "$env_file" | tail -1)"
        [[ -n "$env_entry" ]] || env_entry="$(sed -n 's/^prev_saved_entry=//p' "$env_file" | tail -1)"
        for t in "${CURRENT_TITLES[@]}"; do
            [[ -n "$env_entry" && ( "$t" == "$env_entry" || "$env_entry" == *"$t"* ) ]] && \
                { printf '%s' "$t"; return 0; }
        done
    fi
    printf '%s' "${CURRENT_TITLES[0]:-}"
}

_current_timeout() {
    local val="" t
    if [[ -n "$GRUB_DEFAULTS" && -f "$GRUB_DEFAULTS" ]]; then
        val="$(sed -n 's/^[[:space:]]*GRUB_TIMEOUT=//p' "$GRUB_DEFAULTS" | tail -1 | command tr -d '"\047 ')"
    fi
    if [[ "$val" =~ ^[0-9]+$ ]]; then
        printf '%s' "$val"
        return 0
    fi
    if [[ -n "$GRUB_CFG" ]]; then
        t="$(grep -E '^[[:space:]]*set timeout=[0-9]+$' "$GRUB_CFG" | tail -1 | sed -n 's/.*set timeout=//p' || true)"
        printf '%s' "${t:-0}"
        return 0
    fi
    printf '0'
}

# Current GRUB menu visibility: 1 = hidden, 0 = shown.
_current_hidden() {
    local val=""
    if [[ -n "$GRUB_DEFAULTS" && -f "$GRUB_DEFAULTS" ]]; then
        val="$(sed -n 's/^[[:space:]]*GRUB_TIMEOUT_STYLE=//p' "$GRUB_DEFAULTS" \
              | tail -1 | command tr -d '"\047 ')"
        if [[ -n "$val" ]]; then
            [[ "$val" == hidden ]] && { printf '1'; return 0; }
            printf '0'; return 0
        fi
        # Legacy Ubuntu configuration without GRUB_TIMEOUT_STYLE.
        val="$(grep -E '^[[:space:]]*GRUB_HIDDEN_TIMEOUT=[1-9]' "$GRUB_DEFAULTS" || true)"
        [[ -n "$val" ]] && { printf '1'; return 0; }
    fi
    if [[ -n "$GRUB_CFG" && -f "$GRUB_CFG" ]]; then
        val="$(grep -E '^[[:space:]]*set timeout_style=' "$GRUB_CFG" \
              | tail -1 | sed -n 's/.*set timeout_style=//p' | command tr -d '"\047 ' || true)"
        [[ "$val" == hidden ]] && { printf '1'; return 0; }
    fi
    printf '0'
}

_effective_lists() {
    load_cfg_blocks
    _state_load "$SAVED_STATE" SAVED
    _state_load "$STATE_FILE" PENDING
    DELETED_TITLES="$(_combine_units "$SAVED_DELETE" "$PENDING_DELETE")"
    local order="${PENDING_ORDER:-${SAVED_ORDER:-}}"
    if [[ -n "$order" ]]; then
        _split_titles "$order"
        # Keep titles that still exist in grub.cfg, then append new ones.
        local -A known=()
        local t
        for t in "${CURRENT_TITLES[@]}"; do known["$t"]=1; done
        local -a ordered=()
        for t in "${EFFECTIVE_TITLES[@]}"; do
            [[ -n "${known[$t]:-}" ]] || continue
            ordered+=("$t")
            unset 'known[$t]'
        done
        for t in "${CURRENT_TITLES[@]}"; do
            [[ -n "${known[$t]:-}" ]] || continue
            ordered+=("$t")
            unset 'known[$t]'
        done
        EFFECTIVE_TITLES=("${ordered[@]}")
    else
        EFFECTIVE_TITLES=("${CURRENT_TITLES[@]}")
    fi
    local -a kept=() t
    for t in "${EFFECTIVE_TITLES[@]}"; do
        if ! _is_title_deleted "$t"; then kept+=("$t"); fi
    done
    EFFECTIVE_TITLES=("${kept[@]}")
    EFFECTIVE_DEFAULT="${PENDING_DEFAULT:-${SAVED_DEFAULT:-}}"
    EFFECTIVE_TIMEOUT="${PENDING_TIMEOUT:-${SAVED_TIMEOUT:-}}"
}

EFFECTIVE_DEFAULT=""
EFFECTIVE_TIMEOUT=""

cmd_list() {
    local t
    _effective_lists
    for t in "${EFFECTIVE_TITLES[@]}"; do
        printf '%s\n' "$t"
    done
}

cmd_list_tsv() {
    local t def d
    _effective_lists
    def="${EFFECTIVE_DEFAULT:-$(_current_default_title)}"
    for t in "${EFFECTIVE_TITLES[@]}"; do
        printf '%s\t%s\t0\n' "$t" "$( [[ "$t" == "$def" ]] && printf 1 || printf 0 )"
    done
    if [[ -n "$PENDING_DELETE" ]]; then
        local -a pdel=() IFS="$UNIT"
        read -r -a pdel <<< "$PENDING_DELETE"
        for t in "${pdel[@]}"; do
            printf '%s\t0\t1\n' "$t"
        done
    fi
}

cmd_current_timeout() {
    load_cfg_blocks
    _state_load "$STATE_FILE" PENDING
    _state_load "$SAVED_STATE" SAVED
    printf '%s\n' "${PENDING_TIMEOUT:-${SAVED_TIMEOUT:-$(_current_timeout)}}"
}

cmd_current_hidden() {
    load_cfg_blocks
    _state_load "$STATE_FILE" PENDING
    _state_load "$SAVED_STATE" SAVED
    printf '%s\n' "${PENDING_HIDDEN:-${SAVED_HIDDEN:-$(_current_hidden)}}"
}

cmd_pending() {
    _state_load "$STATE_FILE" PENDING
    printf 'ORDER=%s\nDEFAULT=%s\nTIMEOUT=%s\nDELETE=%s\nHIDDEN=%s\n' \
        "$PENDING_ORDER" "$PENDING_DEFAULT" "$PENDING_TIMEOUT" \
        "$PENDING_DELETE" "$PENDING_HIDDEN"
}

cmd_stage_hidden() {
    local val="${1:-}"
    [[ "$val" == 0 || "$val" == 1 ]] || fail "$(trf efi_bm_bad_timeout "$val")"
    _state_load "$STATE_FILE" PENDING
    PENDING_HIDDEN="$val"
    _state_save "$STATE_FILE" "$PENDING_ORDER" "$PENDING_DEFAULT" \
        "$PENDING_TIMEOUT" "$PENDING_DELETE" "$PENDING_HIDDEN"
    if [[ "$val" == 1 ]]; then
        printf '%s\n' "$(tr efi_bm_staged_hidden_on)"
    else
        printf '%s\n' "$(tr efi_bm_staged_hidden_off)"
    fi
}

cmd_stage_delete() {
    local title="${1:-}" found=0 i
    load_cfg_blocks
    _state_load "$STATE_FILE" PENDING
    for ((i = 0; i < ${#CURRENT_TITLES[@]}; i++)); do
        [[ "${CURRENT_TITLES[$i]}" == "$title" ]] && { found=1; break; }
    done
    (( found )) || fail "$(trf efi_bm_not_in_order "$title")"
    local -a del=() kept=() item
    if [[ -n "$PENDING_DELETE" ]]; then
        local IFS="$UNIT"
        read -r -a del <<< "$PENDING_DELETE"
    fi
    local restoring=0
    for item in "${del[@]}"; do
        if [[ "$item" == "$title" ]]; then
            restoring=1
        else
            kept+=("$item")
        fi
    done
    if (( restoring )); then
        PENDING_DELETE="$(_join_titles "${kept[@]}")"
        _state_save "$STATE_FILE" "$PENDING_ORDER" "$PENDING_DEFAULT" \
            "$PENDING_TIMEOUT" "$PENDING_DELETE" "$PENDING_HIDDEN"
        printf '%s\n' "$(trf efi_bm_restored "$title")"
    else
        if [[ -z "$PENDING_ORDER" ]]; then
            PENDING_ORDER="$(_join_titles "${CURRENT_TITLES[@]}")"
        fi
        kept+=("$title")
        PENDING_DELETE="$(_join_titles "${kept[@]}")"
        _state_save "$STATE_FILE" "$PENDING_ORDER" "$PENDING_DEFAULT" \
            "$PENDING_TIMEOUT" "$PENDING_DELETE" "$PENDING_HIDDEN"
        printf '%s\n' "$(trf efi_bm_staged_delete "$title")"
    fi
}

cmd_discard() {
    rm -f "$STATE_FILE"
    printf '%s\n' "$(tr efi_bm_no_pending)"
}

_compute_move() {
    local title="$1" delta="$2" idx=-1 new_idx i
    local -a removed=() final=()
    [[ "$delta" == "-1" || "$delta" == "1" ]] || fail "$(tr efi_bm_boundary)"
    for ((i = 0; i < ${#EFFECTIVE_TITLES[@]}; i++)); do
        [[ "${EFFECTIVE_TITLES[$i]}" == "$title" ]] && { idx=$i; break; }
    done
    (( idx >= 0 )) || fail "$(trf efi_bm_not_in_order "$title")"
    new_idx=$((idx + delta))
    (( new_idx >= 0 && new_idx < ${#EFFECTIVE_TITLES[@]} )) || fail "$(tr efi_bm_boundary)"
    for ((i = 0; i < ${#EFFECTIVE_TITLES[@]}; i++)); do
        (( i == idx )) && continue
        removed+=("${EFFECTIVE_TITLES[$i]}")
    done
    for ((i = 0; i < ${#removed[@]}; i++)); do
        (( i == new_idx )) && final+=("$title")
        final+=("${removed[$i]}")
    done
    (( ${#final[@]} == ${#removed[@]} )) && final+=("$title")
    printf '%s\n' "${final[@]}"
}

cmd_stage_move() {
    local title="${1:-}" delta="${2:-}" out
    _effective_lists
    out="$(_compute_move "$title" "$delta")" || exit 1
    local -a final=()
    mapfile -t final <<< "$out"
    PENDING_ORDER="$(_join_titles "${final[@]}")"
    _state_save "$STATE_FILE" "$PENDING_ORDER" "$PENDING_DEFAULT" \
        "$PENDING_TIMEOUT" "$PENDING_DELETE" "$PENDING_HIDDEN"
    local joined
    joined="$(IFS=,; printf '%s' "${final[*]}")"
    printf '%s\n' "$(trf efi_bm_staged_order "$joined")"
}

cmd_stage_default() {
    local title="${1:-}" i found=0
    _effective_lists
    for ((i = 0; i < ${#EFFECTIVE_TITLES[@]}; i++)); do
        [[ "${EFFECTIVE_TITLES[$i]}" == "$title" ]] && { found=1; break; }
    done
    (( found )) || fail "$(trf efi_bm_not_in_order "$title")"
    PENDING_DEFAULT="$title"
    _state_save "$STATE_FILE" "$PENDING_ORDER" "$PENDING_DEFAULT" \
        "$PENDING_TIMEOUT" "$PENDING_DELETE" "$PENDING_HIDDEN"
    printf '%s\n' "$(trf efi_bm_staged_default "$title")"
}

cmd_stage_timeout() {
    local sec="${1:-}"
    [[ "$sec" =~ ^[0-9]+$ ]] && (( sec <= 65535 )) || \
        fail "$(trf efi_bm_bad_timeout "$sec")"
    _state_load "$STATE_FILE" PENDING
    PENDING_TIMEOUT="$sec"
    _state_save "$STATE_FILE" "$PENDING_ORDER" "$PENDING_DEFAULT" \
        "$PENDING_TIMEOUT" "$PENDING_DELETE" "$PENDING_HIDDEN"
    printf '%s\n' "$(trf efi_bm_staged_timeout "$sec")"
}

# Update GRUB_DEFAULT / GRUB_TIMEOUT / GRUB_TIMEOUT_STYLE in /etc/default/grub.
update_grub_defaults() {
    local def_idx="$1" timeout="$2" hidden="${3:-}" tmp
    [[ -f "$GRUB_DEFAULTS" ]] || return 0
    cp -p "$GRUB_DEFAULTS" "$GRUB_DEFAULTS.ubr-bak" 2>/dev/null || true
    tmp="$(mktemp "${GRUB_DEFAULTS}.ubr.XXXXXX")"
    awk -v d="$def_idx" -v t="$timeout" -v h="$hidden" '
        /^[[:space:]]*GRUB_DEFAULT=/ {
            if (d != "") print "GRUB_DEFAULT=" d; else print
            next
        }
        /^[[:space:]]*GRUB_TIMEOUT=/ {
            if (t != "") print "GRUB_TIMEOUT=" t; else print
            next
        }
        /^[[:space:]]*GRUB_TIMEOUT_STYLE=/ {
            style_seen = 1
            if (h == "1") print "GRUB_TIMEOUT_STYLE=hidden"
            else if (h == "0") print "GRUB_TIMEOUT_STYLE=menu"
            else print
            next
        }
        /^[[:space:]]*GRUB_HIDDEN_TIMEOUT=/ {
            if (h == "0") print "#" $0
            else print
            next
        }
        { print }
        END {
            if (h != "" && !style_seen)
                print "GRUB_TIMEOUT_STYLE=" (h == "1" ? "hidden" : "menu")
        }
    ' "$GRUB_DEFAULTS" > "$tmp"
    cat "$tmp" > "$GRUB_DEFAULTS"
    rm -f "$tmp"
}

# Set `set timeout_style=...` directly in grub.cfg (external ESP without
# access to the target system's /etc/default/grub).
_set_cfg_timeout_style() {
    local val="$1" style tmp
    [[ -n "$GRUB_CFG" && -f "$GRUB_CFG" ]] || return 0
    style="menu"; [[ "$val" == 1 ]] && style="hidden"
    cp -p "$GRUB_CFG" "$GRUB_CFG.ubr-bak" 2>/dev/null || true
    tmp="$(mktemp "${GRUB_CFG}.ubr.XXXXXX")"
    awk -v s="$style" '
        /^[[:space:]]*set timeout_style=/ {
            if (!done) { print "  set timeout_style=" s; done = 1 } else print
            next
        }
        /^[[:space:]]*set timeout=[0-9]+[[:space:]]*$/ && !done {
            print "  set timeout_style=" s
            done = 1
        }
        { print }
        END { if (!done) print "  set timeout_style=" s }
    ' "$GRUB_CFG" > "$tmp"
    chmod --reference="$GRUB_CFG" "$tmp" 2>/dev/null || chmod 600 "$tmp"
    mv -f "$tmp" "$GRUB_CFG"
}

# Reorder top-level menu blocks in grub.cfg according to EFFECTIVE_TITLES and
# fix the numeric `set default="N"` line to match the new default title.
apply_order_to_cfg() {
    local def_title="$1" i j k n=${#CFG_LINES[@]} first_start=-1
    local -a order_titles=() used=() out=() tail=()
    for ((i = 0; i < ${#EFFECTIVE_TITLES[@]}; i++)); do
        order_titles+=("${EFFECTIVE_TITLES[$i]}")
    done
    (( ${#UNIT_START[@]} > 0 )) || return 0

    for ((i = 1; i <= n; i++)); do used+=(""); done
    for ((i = 0; i < ${#UNIT_START[@]}; i++)); do
        if (( first_start < 0 || UNIT_START[$i] < first_start )); then
            first_start="${UNIT_START[$i]}"
        fi
        for ((j = UNIT_START[$i]; j <= UNIT_END[$i]; j++)); do
            used[$((j - 1))]=1
        done
    done

    # Everything before the first menu unit stays in place; other stray lines
    # between/after units are appended at the end to preserve their settings.
    local limit=$((first_start - 1))
    (( limit < 1 )) && limit=0
    for ((i = 1; i <= n; i++)); do
        [[ "${used[$((i - 1))]}" == "1" ]] && continue
        if (( i <= limit )); then
            out+=("${CFG_LINES[$((i - 1))]}")
        else
            tail+=("${CFG_LINES[$((i - 1))]}")
        fi
    done

    # Index of the default title in the new order.
    local def_idx=0
    for ((i = 0; i < ${#order_titles[@]}; i++)); do
        [[ "${order_titles[$i]}" == "$def_title" ]] && { def_idx=$i; break; }
    done

    for ((i = 0; i < ${#order_titles[@]}; i++)); do
        local t="${order_titles[$i]}" found=-1
        for ((j = 0; j < ${#UNIT_TITLE[@]}; j++)); do
            [[ "${UNIT_TITLE[$j]}" == "$t" ]] && { found=$j; break; }
        done
        (( found >= 0 )) || continue
        for ((k = UNIT_START[$found]; k <= UNIT_END[$found]; k++)); do
            out+=("${CFG_LINES[$((k - 1))]}")
        done
    done
    out+=("${tail[@]}")

    # Fix the generated numeric `set default="N"` line after reordering.
    local -a fixed=()
    for ((i = 0; i < ${#out[@]}; i++)); do
        if [[ "${out[$i]}" =~ ^[[:space:]]*set\ default=\"[0-9]+\"$ ]]; then
            fixed+=("   set default=\"${def_idx}\"")
        else
            fixed+=("${out[$i]}")
        fi
    done

    local tmp
    cp -p "$GRUB_CFG" "$GRUB_CFG.ubr-bak" 2>/dev/null || true
    tmp="$(mktemp "${GRUB_CFG}.ubr.XXXXXX")"
    printf '%s\n' "${fixed[@]}" > "$tmp"
    chmod --reference="$GRUB_CFG" "$tmp" 2>/dev/null || chmod 600 "$tmp"
    mv -f "$tmp" "$GRUB_CFG"
}

# Set `set timeout=N` directly in grub.cfg when the target has no
# /etc/default/grub (e.g. a standalone ESP with its own grub.cfg).
_set_cfg_timeout() {
    local sec="$1" tmp
    [[ -n "$GRUB_CFG" && -f "$GRUB_CFG" ]] || return 0
    cp -p "$GRUB_CFG" "$GRUB_CFG.ubr-bak" 2>/dev/null || true
    tmp="$(mktemp "${GRUB_CFG}.ubr.XXXXXX")"
    awk -v t="$sec" '
        /^[[:space:]]*set timeout=[0-9]+[[:space:]]*$/ {
            if (!done) { print "set timeout=" t; done = 1 } else print
            next
        }
        { print }
        END { if (!done) print "set timeout=" t }
    ' "$GRUB_CFG" > "$tmp"
    chmod --reference="$GRUB_CFG" "$tmp" 2>/dev/null || chmod 600 "$tmp"
    mv -f "$tmp" "$GRUB_CFG"
}

_set_cfg_default() {
    local idx="$1" tmp
    [[ -n "$GRUB_CFG" && -f "$GRUB_CFG" ]] || return 0
    cp -p "$GRUB_CFG" "$GRUB_CFG.ubr-bak" 2>/dev/null || true
    tmp="$(mktemp "${GRUB_CFG}.ubr.XXXXXX")"
    awk -v d="$idx" '
        /^[[:space:]]*set default="[0-9]+"[[:space:]]*$/ {
            if (!done) { print "   set default=\"" d "\""; done = 1 } else print
            next
        }
        { print }
        END { if (!done) print "   set default=\"" d "\"" }
    ' "$GRUB_CFG" > "$tmp"
    chmod --reference="$GRUB_CFG" "$tmp" 2>/dev/null || chmod 600 "$tmp"
    mv -f "$tmp" "$GRUB_CFG"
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

cmd_commit() {
    _state_load "$STATE_FILE" PENDING
    _state_load "$SAVED_STATE" SAVED
    local order="${PENDING_ORDER:-${SAVED_ORDER:-}}"
    local def="${PENDING_DEFAULT:-${SAVED_DEFAULT:-}}"
    local timeout="${PENDING_TIMEOUT:-${SAVED_TIMEOUT:-}}"
    local hidden="${PENDING_HIDDEN:-}"
    local del
    del="$(_combine_units "$SAVED_DELETE" "$PENDING_DELETE")"
    local out=""

    if [[ -n "$order" || -n "$def" || -n "$timeout" || -n "$del" || -n "$hidden" ]]; then
        load_cfg_blocks
        local cur_def="${def:-$(_current_default_title)}"
        # Showing the menu with a 0-second timeout would still hide it.
        if [[ "$hidden" == 0 && -z "$timeout" && "$(_current_timeout)" == 0 ]]; then
            timeout=5
        fi
        if [[ -n "$hidden" ]]; then
            if [[ -n "$GRUB_DEFAULTS" && -f "$GRUB_DEFAULTS" ]]; then
                update_grub_defaults "" "" "$hidden"
            fi
            if [[ "$hidden" == 1 ]]; then
                out+="$(tr efi_bm_committed_hidden_hide)"$'\n'
            else
                out+="$(tr efi_bm_committed_hidden_show)"$'\n'
            fi
        fi
        if [[ -n "$timeout" ]]; then
            if [[ -n "$GRUB_DEFAULTS" && -f "$GRUB_DEFAULTS" ]]; then
                update_grub_defaults "" "$timeout"
            else
                _set_cfg_timeout "$timeout"
            fi
            out+="$(trf efi_bm_committed_timeout "$timeout")"$'\n'
        fi
        if [[ -z "$UBR_ESP_DEV" ]]; then
            cmd_update_grub
            # Re-read the freshly generated grub.cfg before reordering/removal.
            load_cfg_blocks
        fi
        local -A known=()
        local t
        for t in "${CURRENT_TITLES[@]}"; do known["$t"]=1; done
        local -a desired=()
        if [[ -n "$order" ]]; then
            _split_titles "$order"
            for t in "${EFFECTIVE_TITLES[@]}"; do
                [[ -n "${known[$t]:-}" ]] || continue
                desired+=("$t")
                unset 'known[$t]'
            done
            for t in "${CURRENT_TITLES[@]}"; do
                [[ -n "${known[$t]:-}" ]] || continue
                desired+=("$t")
                unset 'known[$t]'
            done
        else
            desired=("${CURRENT_TITLES[@]}")
        fi
        DELETED_TITLES="$del"
        EFFECTIVE_TITLES=()
        for t in "${desired[@]}"; do
            if ! _is_title_deleted "$t"; then EFFECTIVE_TITLES+=("$t"); fi
        done
        (( ${#EFFECTIVE_TITLES[@]} > 0 )) || fail "$(tr efi_bm_no_delete)"
        if _is_title_deleted "$cur_def"; then
            cur_def="${EFFECTIVE_TITLES[0]}"
        fi
        if [[ -n "$PENDING_DELETE" ]]; then
            local -a pdel=() IFS="$UNIT"
            read -r -a pdel <<< "$PENDING_DELETE"
            for t in "${pdel[@]}"; do
                out+="$(trf efi_bm_deleted "$t")"$'\n'
            done
        fi
        apply_order_to_cfg "$cur_def"
        if [[ -n "$hidden" && -z "$GRUB_DEFAULTS" ]]; then
            _set_cfg_timeout_style "$hidden"
        fi
        local joined
        joined="$(IFS=,; printf '%s' "${EFFECTIVE_TITLES[*]}")"
        out+="$(trf efi_bm_committed_order "$joined")"$'\n'
        # Store the resulting numeric default so subsequent rebuilds agree.
        local idx=0 i
        for ((i = 0; i < ${#EFFECTIVE_TITLES[@]}; i++)); do
            [[ "${EFFECTIVE_TITLES[$i]}" == "$cur_def" ]] && { idx=$i; break; }
        done
        if [[ -n "$def" || -n "$order" || -n "$del" ]]; then
            if [[ -n "$GRUB_DEFAULTS" && -f "$GRUB_DEFAULTS" ]]; then
                update_grub_defaults "$idx" ""
            else
                _set_cfg_default "$idx"
            fi
        fi
        _state_save "$SAVED_STATE" "$order" "$cur_def" "$timeout" "$del"
        rm -f "$STATE_FILE"
    else
        [[ -z "$UBR_ESP_DEV" ]] && cmd_update_grub
        out="$(tr efi_bm_no_pending)"$'\n'
    fi
    printf '%s' "$out"
}

# Find the block index for one menu title.
_find_block() {
    local title="$1" i
    for ((i = 0; i < ${#UNIT_TITLE[@]}; i++)); do
        [[ "${UNIT_TITLE[$i]}" == "$title" ]] && { printf '%s' "$i"; return 0; }
    done
    fail "$(trf efi_bm_not_in_order "$title")"
}

# Emit NUL-delimited key/value details for one menuentry/submenu block.
cmd_detail() {
    local title="${1:-}" idx s e header rest qpos q quote tail
    local -a body=()
    local line trimmed lead indent linux_line="" initrd_line="" extra=""
    local linux_pos=-1 initrd_pos=-1
    load_cfg_blocks
    idx="$(_find_block "$title")" || exit 1
    s="${UNIT_START[$idx]}"; e="${UNIT_END[$idx]}"
    header="${CFG_LINES[$((s - 1))]}"

    rest="${header#"${header%%[![:space:]]*}"}"
    [[ "$rest" == menuentry* ]] && rest="${rest#menuentry }"
    [[ "$rest" == submenu* ]] && rest="${rest#submenu }"
    q="${rest:0:1}"
    if [[ "$q" != "'" && "$q" != '"' ]]; then
        q="'"
        rest="${rest#* }"
    fi
    qpos=1
    while (( qpos < ${#rest} )); do
        if [[ "${rest:$qpos:1}" == "$q" && "${rest:$((qpos - 1)):1}" != '\' ]]; then
            break
        fi
        qpos=$((qpos + 1))
    done
    title="${rest:1:$((qpos - 1))}"
    tail="${rest:$((qpos + 1))}"

    indent=""
    for ((i = s + 1; i <= e - 1; i++)); do
        line="${CFG_LINES[$((i - 1))]}"
        trimmed="${line#"${line%%[![:space:]]*}"}"
        lead="${line%%"$trimmed"}"
        [[ -n "$indent" ]] || indent="$lead"
        if [[ -z "$linux_line" && "$trimmed" =~ ^linux[[:space:]]+ ]]; then
            linux_line="${trimmed#linux}"
            linux_line="${linux_line#"${linux_line%%[![:space:]]*}"}"
            linux_pos="${#body[@]}"
        elif [[ -z "$initrd_line" && "$trimmed" =~ ^initrd[[:space:]]+ ]]; then
            initrd_line="${trimmed#initrd}"
            initrd_line="${initrd_line#"${initrd_line%%[![:space:]]*}"}"
            initrd_pos="${#body[@]}"
        elif [[ -n "$indent" && "$line" == "$indent"* ]]; then
            body+=("${line#"$indent"}")
        else
            body+=("$trimmed")
        fi
    done
    if (( ${#body[@]} > 0 )); then
        extra="$(printf '%s\n' "${body[@]}")"
    fi

    local cfg_rel
    if [[ -n "$ESP_DIR" && "$GRUB_CFG" == "$ESP_DIR"* ]]; then
        cfg_rel="/${GRUB_CFG#"$ESP_DIR"}"
    elif [[ -n "$ROOT_DIR" && "$GRUB_CFG" == "$ROOT_DIR"* ]]; then
        cfg_rel="/${GRUB_CFG#"$ROOT_DIR"}"
    else
        cfg_rel="$GRUB_CFG"
    fi
    cfg_rel="/${cfg_rel#/}"

    local -a kv=()
    kv+=("CONFIG" "$GRUB_CFG" "CFG_REL" "$cfg_rel" "KIND" "${header%% *}" "QUOTE" "$q" \
         "TITLE" "$title" "TAIL" "$tail" "LINUX" "$linux_line" \
         "INITRD" "$initrd_line" "EXTRA" "$extra" \
         "LINUX_POS" "$linux_pos" "INITRD_POS" "$initrd_pos" \
         "START" "$s" "END" "$e" "INDENT" "$indent")
    local i
    for ((i = 0; i < ${#kv[@]}; i += 2)); do
        printf '%s\0%s\0' "${kv[$i]}" "${kv[$((i + 1))]}"
    done
}

# Apply NUL-delimited edited details from a file back to grub.cfg.
cmd_edit_entry() {
    local file="${1:-}" key val idx s e header first_line kind q tail new_title line
    local -A D=()
    [[ -f "$file" ]] || fail "$(tr efi_grub_detail_no_cfg)"
    while IFS= read -r -d '' key && IFS= read -r -d '' val; do
        D["$key"]="$val"
    done < "$file"

    load_cfg_blocks
    local cfg_rel="/${GRUB_CFG#"$ESP_DIR"}"
    if [[ -n "$ROOT_DIR" && "$GRUB_CFG" == "$ROOT_DIR"* ]]; then
        cfg_rel="/${GRUB_CFG#"$ROOT_DIR"}"
    fi
    cfg_rel="/${cfg_rel#/}"
    if [[ -n "${D[CFG_REL]:-}" ]]; then
        [[ "${D[CFG_REL]}" == "$cfg_rel" ]] || fail "$(tr efi_grub_detail_no_cfg)"
    else
        [[ "${D[CONFIG]:-}" == "$GRUB_CFG" ]] || fail "$(tr efi_grub_detail_no_cfg)"
    fi
    idx="$(_find_block "${D[OLD_TITLE]:-}")" || exit 1
    s="${UNIT_START[$idx]}"; e="${UNIT_END[$idx]}"
    header="${CFG_LINES[$((s - 1))]}"
    first_line="${header#"${header%%[![:space:]]*}"}"
    kind="menuentry"
    [[ "$first_line" == submenu* ]] && kind="submenu"
    q="${D[QUOTE]:-\'}"
    [[ "$q" == "'" || "$q" == '"' ]] || q="'"
    tail="${D[TAIL]:-}"
    new_title="${D[TITLE]:-}"
    new_title="${new_title//\\/\\\\}"
    new_title="${new_title//$q/\\$q}"

    local indent="${D[INDENT]:-$'\t'}"
    local lp="${D[LINUX_POS]:--1}" ip="${D[INITRD_POS]:--1}"
    local linux_txt="${D[LINUX]:-}" initrd_txt="${D[INITRD]:-}"
    local -a extra_lines=() rebuilt=() body=()
    if [[ -n "${D[EXTRA]:-}" ]]; then
        while IFS= read -r line; do
            extra_lines+=("$line")
        done <<< "${D[EXTRA]}"
    fi
    local n_extra=${#extra_lines[@]} i
    for ((i = 0; i <= n_extra; i++)); do
        if (( i == lp )) && [[ -n "$linux_txt" ]]; then
            body+=("${indent}linux"$'\t'"$linux_txt")
        fi
        if (( i == ip )) && [[ -n "$initrd_txt" ]]; then
            body+=("${indent}initrd"$'\t'"$initrd_txt")
        fi
        (( i < n_extra )) && body+=("${indent}${extra_lines[$i]}")
    done
    rebuilt+=("${first_line%%[![:space:]]*}${kind} ${q}${new_title}${q}${tail}")
    rebuilt+=("${body[@]}")
    rebuilt+=("${CFG_LINES[$((e - 1))]}")

    local -a final=() i
    for ((i = 0; i < s - 1; i++)); do final+=("${CFG_LINES[$i]}"); done
    final+=("${rebuilt[@]}")
    for ((i = e; i < ${#CFG_LINES[@]}; i++)); do final+=("${CFG_LINES[$i]}"); done

    cp -p "$GRUB_CFG" "$GRUB_CFG.ubr-bak" 2>/dev/null || true
    local tmp
    tmp="$(mktemp "${GRUB_CFG}.ubr.XXXXXX")"
    printf '%s\n' "${final[@]}" > "$tmp"
    chmod --reference="$GRUB_CFG" "$tmp" 2>/dev/null || chmod 600 "$tmp"
    mv -f "$tmp" "$GRUB_CFG"
    sync
    printf '%s\n' "$(trf efi_grub_detail_saved "${D[TITLE]:-}")"
}

case "${1:-}" in
    list)            cmd_list ;;
    list-tsv)        cmd_list_tsv ;;
    current-timeout) cmd_current_timeout ;;
    current-hidden)  cmd_current_hidden ;;
    stage-hidden)    cmd_stage_hidden "${2:-}" ;;
    stage-move)      cmd_stage_move "${2:-}" "${3:-}" ;;
    stage-default)   cmd_stage_default "${2:-}" ;;
    stage-timeout)   cmd_stage_timeout "${2:-}" ;;
    stage-delete)    cmd_stage_delete "${2:-}" ;;
    pending)         cmd_pending ;;
    commit)          ESP_MODE="rw"; cmd_commit ;;
    discard)         cmd_discard ;;
    update-grub)     cmd_update_grub ;;
    detail)          cmd_detail "${2:-}" ;;
    edit-entry)      ESP_MODE="rw"; cmd_edit_entry "${2:-}" ;;
    *)               exit 1 ;;
esac
