#!/bin/bash
# Disable ESP boot loaders belonging to deleted UEFI NVRAM entries.
#
# Some firmwares re-enumerate EFI executables on every POST and recreate the
# NVRAM boot option we just deleted. This helper backs up the matching files
# from the ESP to a user-chosen directory on another filesystem and only then
# removes them from the ESP, leaving the EFI partition clean.
#
# Usage:
#   efi-disable.sh --backup-dir DIR --bootnum Boot0003 [--bootnum Boot0004 ...]
#
# Files are copied and SHA-256 verified before any ESP file is removed.
# If anything fails, the ESP is left untouched and the partial backup is
# cleaned up.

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

# --- validate user-chosen backup directory ---
[[ -d "$BACKUP_DIR" ]] || fail "$(trf efi_disable_bad_dir "$BACKUP_DIR")"
[[ -w "$BACKUP_DIR" ]] || fail "$(trf efi_disable_bad_dir "$BACKUP_DIR")"
BACKUP_DIR="$(cd "$BACKUP_DIR" && pwd -P)"

raw_bm="$(efibootmgr -v 2>/dev/null)" || fail "$(tr efi_bm_read_failed)"

# Resolve one bootnum into: ESP UUID + EFI/<DIR> path (relative to ESP).
parse_entry() {
    local num="$1" line="" uuid="" epath="" p=""
    while IFS= read -r line; do
        [[ "$line" =~ ^${num}\*?[[:space:]] ]] || continue
        break
    done <<< "$raw_bm"
    [[ -n "$line" ]] || return 1
    local re='HD\([^,]+,[^,]+,([0-9A-Fa-f-]+),[^)]*\)/(\\EFI\\[^[:space:]]+)'
    if [[ "$line" =~ $re ]]; then
        uuid="${BASH_REMATCH[1]}"
        epath="${BASH_REMATCH[2]}"
    else
        return 1
    fi
    p="${epath//\\//}"
    [[ "$p" =~ ^(/EFI/[^/]+)/ ]] || return 1
    printf '%s\t%s\n' "$uuid" "${BASH_REMATCH[1]}"
}

# Locate (or mount) the ESP identified by UUID.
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

# Each line of FILES: relative-path-under-ESP \t sha256
declare -a FILES=()
declare -A SEEN_FILES=()
add_file() {
    local rel="$1" sha
    [[ -n "${SEEN_FILES[$rel]:-}" ]] && return 0
    [[ -f "$ESP_MOUNT/$rel" ]] || return 0
    sha="$(sha256sum "$ESP_MOUNT/$rel" | awk '{print $1}')"
    FILES+=("$rel"$'\t'"$sha")
    SEEN_FILES["$rel"]=1
}

add_group() {
    local uuid="$1" efi_dir="$2" dir_name="${efi_dir##*/}"
    local dir_lower="${dir_name,,}" found="" d f sha
    resolve_esp "$uuid" || return 1
    # Backup directory must not be inside the ESP.
    if [[ "$BACKUP_DIR" == "$ESP_MOUNT" || "$BACKUP_DIR" == "$ESP_MOUNT"/* ]]; then
        fail "$(tr efi_disable_in_esp)"
    fi
    for d in "$ESP_MOUNT/EFI"/*; do
        [[ -d "$d" ]] || continue
        local base="${d##*/}"
        if [[ "${base,,}" == "$dir_lower" ]]; then
            found="$base"
            break
        fi
    done
    if [[ -z "$found" ]]; then
        [[ -d "$ESP_MOUNT/$efi_dir" ]] || return 0
        found="${efi_dir##*/}"
    fi
    local real_dir="$ESP_MOUNT/EFI/$found"
    while IFS= read -r -d '' f; do
        add_file "${f#"$ESP_MOUNT/"}"
    done < <(find "$real_dir" -type f -print0 2>/dev/null || true)

    # Ubuntu-style shim installs a copy at EFI/BOOT/bootx64.efi plus
    # fbx64.efi / mmx64.efi. Remove those too when they match files in
    # the deleted vendor directory, otherwise firmware may still boot them.
    local -A dir_shas=()
    for f in "${FILES[@]}"; do
        dir_shas["${f#*$'\t'}"]=1
    done
    local boot_dir="" bf bsha boot_matched=0
    for boot_dir in "$ESP_MOUNT/EFI/BOOT" "$ESP_MOUNT/EFI/Boot"; do
        [[ -d "$boot_dir" ]] || continue
        for bf in "$boot_dir"/bootx64.efi "$boot_dir"/BOOTX64.EFI; do
            [[ -f "$bf" ]] || continue
            bsha="$(sha256sum "$bf" | awk '{print $1}')"
            [[ -n "${dir_shas[$bsha]:-}" ]] && boot_matched=1
        done
        while IFS= read -r -d '' bf; do
            bsha="$(sha256sum "$bf" | awk '{print $1}')"
            if (( boot_matched )) || [[ -n "${dir_shas[$bsha]:-}" ]]; then
                add_file "${bf#"$ESP_MOUNT/"}"
            fi
        done < <(find "$boot_dir" -maxdepth 1 -type f \( -iname 'bootx64.efi' -o -iname 'fbx64.efi' -o -iname 'mmx64.efi' \) -print0 2>/dev/null || true)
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
    IFS=$'\t' read -r uuid efi_dir <<< "$target"
    add_group "$uuid" "$efi_dir" || fail "$(trf efi_disable_esp_mount "$uuid")"
done

(( ${#FILES[@]} > 0 )) || { printf '%s\n' "$(tr efi_disable_nothing)"; exit 0; }

# Verify free space on the backup filesystem before copying anything.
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

# Copy + verify all files first; on any error roll back and leave ESP intact.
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

# Verification passed: now remove the ESP copies.
for entry in "${FILES[@]}"; do
    rel="${entry%%$'\t'*}"
    rm -f "$ESP_MOUNT/$rel"
done
# Remove emptied vendor directories (keep ESP/EFI itself).
for target in "${targets[@]}"; do
    IFS=$'\t' read -r uuid efi_dir <<< "$target"
    d_lower="${efi_dir##*/}"
    d_lower="${d_lower,,}"
    for d in "$ESP_MOUNT/EFI"/*; do
        [[ -d "$d" ]] || continue
        base="${d##*/}"
        if [[ "${base,,}" == "$d_lower" ]]; then
            find "$d" -depth -type d -empty -delete 2>/dev/null || true
            break
        fi
    done
done
sync

printf '%s\n' "$(trf efi_disable_done "${#FILES[@]}" "$dest")"
