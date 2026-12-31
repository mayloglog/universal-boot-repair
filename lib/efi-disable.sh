#!/bin/bash
# Disable the ESP boot loader belonging to a deleted UEFI NVRAM entry.
#
# Some firmwares re-enumerate EFI executables on every POST and recreate the
# NVRAM boot option we just deleted. This helper backs up the matching files
# from the ESP to a user-chosen directory on another filesystem and only then
# removes them from the ESP, leaving the EFI partition clean.
#
# Safety rules (after the multi-distro false-delete incident):
#   * Only the exact .efi named in the entry's Device Path is removed, plus
#     companion files in that SAME vendor directory when the whole directory
#     belongs exclusively to the deleted entry.
#   * Never delete files merely because their SHA-256 matches (multiple
#     distributions ship byte-identical shim/grub binaries).
#   * Never touch EFI/BOOT/* unless the deleted entry itself points there.
#   * Any ESP file referenced by another (still active) NVRAM entry is
#     protected and never removed.
#
# Usage:
#   efi-disable.sh --backup-dir DIR --bootnum Boot0003 [--bootnum Boot0004 ...]

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"

BACKUP_DIR=""
BOOTNUMS=()
MOUNTED_BY_US=0
ESP_MOUNT=""
TMP_WORK=""

fail() { printf '%s\n' "$*" >&2; exit 1; }

cleanup() {
    if (( MOUNTED_BY_US )) && [[ -n "$ESP_MOUNT" ]]; then
        umount "$ESP_MOUNT" >/dev/null 2>&1 || true
        rmdir "$ESP_MOUNT" >/dev/null 2>&1 || true
    fi
    if [[ -n "$TMP_WORK" ]]; then
        rm -rf "$TMP_WORK"
    fi
    return 0
}
trap cleanup EXIT

while (( $# > 0 )); do
    case "$1" in
        --backup-dir)
            (( $# >= 2 )) || fail "$(tr efi_disable_bad_args)"
            BACKUP_DIR="$2"; shift 2 ;;
        --bootnum)
            (( $# >= 2 )) || fail "$(tr efi_disable_bad_args)"
            BOOTNUMS+=("$2"); shift 2 ;;
        *)
            fail "$(tr efi_disable_bad_args)" ;;
    esac
done

[[ -n "$BACKUP_DIR" && ${#BOOTNUMS[@]} -gt 0 ]] || fail "$(tr efi_disable_bad_args)"
command -v efibootmgr >/dev/null 2>&1 || fail "$(tr efi_bm_no_tool)"
command -v blkid >/dev/null 2>&1 || fail "$(tr efi_disable_no_blkid)"
command -v sha256sum >/dev/null 2>&1 || fail "$(tr efi_disable_no_sha256)"

[[ -d "$BACKUP_DIR" ]] || fail "$(trf efi_disable_bad_dir "$BACKUP_DIR")"
[[ -w "$BACKUP_DIR" ]] || fail "$(trf efi_disable_bad_dir "$BACKUP_DIR")"
BACKUP_DIR="$(cd "$BACKUP_DIR" && pwd -P)"

raw_bm="$(efibootmgr -v 2>/dev/null)" || fail "$(tr efi_bm_read_failed)"

# Extract PARTUUID and the exact /EFI/.../<name>.efi path from a line.
# The trailing "0000424f" (EFI end-of-device-path / "BO" marker) is stripped.
extract_efi_path() {
    local line="$1" p="" uuid=""
    local re='HD\([^,]+,[^,]+,([0-9A-Fa-f-]+),[^)]*\)/(\\EFI\\[^[:space:]]+)'
    [[ "$line" =~ $re ]] || return 1
    uuid="${BASH_REMATCH[1]}"
    p="${BASH_REMATCH[2]//\\//}"
    local pathre='^(/EFI/.*\.[Ee][Ff][Ii])'
    [[ "$p" =~ $pathre ]] || return 1
    printf '%s\t%s' "$uuid" "${BASH_REMATCH[1]}"
}

# Resolve an exact ESP-relative path to its real on-disk casing (FAT32 is
# case-insensitive but Linux preserves the original case in directory entries).
real_esp_path() {
    local rel="${1#/}" part rest="" cur="$ESP_MOUNT" d
    IFS='/' read -r -a _segs <<< "$rel"
    local -a segs=("${_segs[@]}")
    local i
    for ((i = 0; i < ${#segs[@]}; i++)); do
        part="${segs[$i]}"
        [[ -n "$part" ]] || continue
        local found=""
        for d in "$cur"/*; do
            [[ -e "$d" || -L "$d" ]] || continue
            if [[ "${d##*/}" == "$part" ]]; then
                found="${d##*/}"; break
            fi
            if [[ "${d##*/,,}" == "${part,,}" && -z "$found" ]]; then
                found="${d##*/}"
            fi
        done
        [[ -n "$found" ]] || return 1
        rest="${rest:+$rest/}$found"
        cur="$cur/$found"
    done
    printf '%s' "$rest"
}

# Build the protection set: every ESP path still referenced by a NVRAM entry
# that is NOT being deleted.
declare -A PROTECTED=()
while IFS= read -r line; do
    [[ "$line" =~ ^(Boot[0-9A-Fa-f]{4})\*?[[:space:]] ]] || continue
    num="${BASH_REMATCH[1]}"
    skip=0
    for del in "${BOOTNUMS[@]}"; do
        [[ "$del" == Boot* ]] || del="Boot$del"
        [[ "$num" == "$del" ]] && { skip=1; break; }
    done
    (( skip )) && continue
    pair="$(extract_efi_path "$line")" || continue
    ep="${pair#*$'\t'}"
    PROTECTED["${ep,,}"]=1
done <<< "$raw_bm"

# Resolve one deleted bootnum into: PARTUUID \t exact /EFI/.../<file>.efi
parse_entry() {
    local num="$1" line=""
    while IFS= read -r line; do
        [[ "$line" =~ ^${num}\*?[[:space:]] ]] || continue
        break
    done <<< "$raw_bm"
    [[ -n "$line" ]] || return 1
    extract_efi_path "$line"
}

resolve_esp() {
    local uuid="$1" dev="" tgt="" cand
    # HD(...,GPT,<uuid>,...) carries the GPT PARTUUID, not the FAT volume UUID.
    dev="$(blkid -t "PARTUUID=$uuid" -o device 2>/dev/null | head -n1 || true)"
    if [[ -z "$dev" && -e "/dev/disk/by-partuuid/$uuid" ]]; then
        dev="$(readlink -f "/dev/disk/by-partuuid/$uuid")"
    fi
    [[ -n "$dev" ]] || dev="$(blkid -U "$uuid" 2>/dev/null || true)"
    [[ -n "$dev" ]] || return 1
    tgt="$(findmnt -S "$dev" -n -o TARGET 2>/dev/null | head -n1 || true)"
    if [[ -n "$tgt" && -d "$tgt/EFI" ]]; then
        ESP_MOUNT="$tgt"
        return 0
    fi
    for cand in /boot /boot/efi /efi; do
        if [[ -d "$cand/EFI" ]] && [[ "$(findmnt -T "$cand" -n -o SOURCE 2>/dev/null || true)" == "$dev" ]]; then
            ESP_MOUNT="$cand"
            return 0
        fi
    done
    TMP_WORK="$(mktemp -d)"
    ESP_MOUNT="$TMP_WORK/esp"
    mkdir -p "$ESP_MOUNT"
    mount "$dev" "$ESP_MOUNT" >/dev/null 2>&1 || { ESP_MOUNT=""; TMP_WORK=""; return 1; }
    MOUNTED_BY_US=1
    return 0
}

declare -a FILES=()
declare -A SEEN_FILES=()
add_file() {
    local rel="$1" key="${1,,}" sha
    [[ -n "${SEEN_FILES[$rel]:-}" ]] && return 0
    [[ -n "${PROTECTED[$key]:-}" ]] && { printf '%s\n' "$(trf efi_disable_protected "$rel")" >&2; return 0; }
    [[ -f "$ESP_MOUNT/$rel" ]] || return 0
    sha="$(sha256sum "$ESP_MOUNT/$rel" | awk '{print $1}')"
    FILES+=("$rel"$'\t'"$sha")
    SEEN_FILES["$rel"]=1
}

add_target() {
    local uuid="$1" exact="$2" lower="${exact,,}"
    local real="" dir_rel="" dir_name="" vendor_lower="" d base
    resolve_esp "$uuid" || return 1
    if [[ "$BACKUP_DIR" == "$ESP_MOUNT" || "$BACKUP_DIR" == "$ESP_MOUNT"/* ]]; then
        fail "$(tr efi_disable_in_esp)"
    fi
    real="$(real_esp_path "${exact#/}")" || return 0
    add_file "$real"
    dir_rel="${real%/*}"
    dir_name="${dir_rel##*/}"
    vendor_lower="${dir_name,,}"
    # EFI/BOOT holds the shared removable fallback; never sweep its siblings.
    [[ "$vendor_lower" == "boot" ]] && return 0

    # Only remove companion files from the SAME vendor directory when no other
    # active NVRAM entry references anything in that directory.
    for d in "$ESP_MOUNT/EFI"/*; do
        [[ -d "$d" ]] || continue
        base="${d##*/}"
        [[ "${base,,}" == "$vendor_lower" ]] || continue
        for f in "$d"/*; do
            [[ -f "$f" ]] || continue
            local k="/EFI/$base/${f##*/}"
            [[ -n "${PROTECTED[${k,,}]:-}" ]] && return 0
        done
        for f in "$d"/*; do
            [[ -f "$f" ]] || continue
            add_file "/EFI/$base/${f##*/}"
        done
        break
    done
    return 0
}

declare -a targets=()
for num in "${BOOTNUMS[@]}"; do
    [[ "$num" == Boot* ]] || num="Boot$num"
    parsed="$(parse_entry "$num")" || continue
    targets+=("$parsed")
done

(( ${#targets[@]} > 0 )) || fail "$(tr efi_disable_no_match)"

for target in "${targets[@]}"; do
    IFS=$'\t' read -r uuid exact <<< "$target"
    add_target "$uuid" "$exact" || fail "$(trf efi_disable_esp_mount "$uuid")"
done

(( ${#FILES[@]} > 0 )) || { printf '%s\n' "$(tr efi_disable_nothing)"; exit 0; }

need_kb=0
for entry in "${FILES[@]}"; do
    rel="${entry%%$'\t'*}"
    sz="$(stat -c %s "$ESP_MOUNT/$rel" 2>/dev/null || echo 0)"
    need_kb=$(( need_kb + (sz + 1023) / 1024 ))
done
avail_kb="$(df -Pk "$BACKUP_DIR" | awk 'NR==2 {print $4}')"
(( avail_kb > need_kb + 1024 )) || fail "$(trf efi_disable_no_space "$BACKUP_DIR")"

dest="$BACKUP_DIR/universal-boot-repair/efi-disabled/$(date +%Y%m%d-%H%M%S)"
suffix=2
while [[ -e "$dest" ]]; do
    dest="$BACKUP_DIR/universal-boot-repair/efi-disabled/$(date +%Y%m%d-%H%M%S)-$suffix"
    (( suffix++ ))
done
mkdir -p "$dest"

for entry in "${FILES[@]}"; do
    rel="${entry%%$'\t'*}"
    want="${entry#*$'\t'}"
    mkdir -p "$dest/$(dirname "$rel")"
    cp --preserve=timestamps "$ESP_MOUNT/$rel" "$dest/$rel" || { rm -rf "$dest"; fail "$(trf efi_disable_copy_failed "$rel")"; }
    got="$(sha256sum "$dest/$rel" | awk '{print $1}')"
    if [[ "$got" != "$want" ]]; then
        rm -rf "$dest"
        fail "$(trf efi_disable_verify_failed "$rel")"
    fi
done
sync

for entry in "${FILES[@]}"; do
    rel="${entry%%$'\t'*}"
    rm -f "$ESP_MOUNT/$rel"
done
# Remove emptied vendor directories (keep ESP/EFI itself; never delete EFI/BOOT).
for target in "${targets[@]}"; do
    IFS=$'\t' read -r uuid exact <<< "$target"
    dir_rel="${exact%/*}"
    vendor_lower="${dir_rel##*/}"
    vendor_lower="${vendor_lower,,}"
    [[ "$vendor_lower" == "boot" ]] && continue
    for d in "$ESP_MOUNT/EFI"/*; do
        [[ -d "$d" ]] || continue
        base="${d##*/}"
        [[ "${base,,}" == "$vendor_lower" ]] || continue
        find "$d" -depth -type d -empty -delete 2>/dev/null || true
        break
    done
done
sync

printf '%s\n' "$(trf efi_disable_done "${#FILES[@]}" "$dest")"
