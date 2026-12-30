#!/bin/bash
# EFI System Partition picker and GRUB config resolver for cross-disk editing.
#
# Can be run directly or sourced by other scripts:
#   esp-target.sh list              # TSV: dev \t desc \t mountpoint \t uuid \t partuuid
#   esp-target.sh summary <dev>     # localized summary of one EFI partition
#   esp-target.sh check <dev>       # verify a block device is a FAT/ESP candidate
#
# Sourced helpers:
#   esp_list_candidates             # populates ESP_CANDIDATES / ESP_CAND_DESC
#   esp_summary <dev>               # prints localized efi_part_summary
#   esp_resolve_grub <dev> <ro|rw>  # resolves GRUB_CFG, GRUB_DEFAULTS, GRUB_ENV
#   esp_cleanup                     # unmounts temporary mounts recorded in MOUNT_DIRS
#
# A typical Ubuntu/Debian ESP contains only a stub EFI/<vendor>/grub.cfg with
# `search.fs_uuid <UUID> root` and `configfile ($root)/boot/grub/grub.cfg`.
# esp_resolve_grub follows that stub to the real menu on the target root
# partition, so another disk's GRUB menu can be inspected and edited safely.

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"

ESP_CANDIDATES=()
ESP_CAND_DESC=()
MOUNT_DIRS=()
ESP_DIR=""
ROOT_DIR=""
GRUB_CFG=""
GRUB_DEFAULTS=""
GRUB_ENV=""

fail() { printf '%s\n' "$*" >&2; return 1; }

_lsblk_field() {
    local line="$1" key="$2"
    if [[ "$line" =~ (^|[[:space:]])${key}=\"([^\"]*)\" ]]; then
        printf '%s' "${BASH_REMATCH[2]}"
    fi
}

_is_esp_fs() {
    case "$1" in
        vfat|fat*|msdos) return 0 ;;
        *)               return 1 ;;
    esac
}

esp_list_candidates() {
    local line name type fstype size label mnt uuid partuuid dev desc
    ESP_CANDIDATES=()
    ESP_CAND_DESC=()
    while IFS= read -r line; do
        name="$(_lsblk_field "$line" NAME)"
        type="$(_lsblk_field "$line" TYPE)"
        fstype="$(_lsblk_field "$line" FSTYPE)"
        size="$(_lsblk_field "$line" SIZE)"
        label="$(_lsblk_field "$line" LABEL)"
        mnt="$(_lsblk_field "$line" MOUNTPOINT)"
        uuid="$(_lsblk_field "$line" UUID)"
        partuuid="$(_lsblk_field "$line" PARTUUID)"
        [[ "$type" == "part" ]] || continue
        _is_esp_fs "$fstype" || continue
        if [[ "$name" == /dev/* ]]; then dev="$name"; else dev="/dev/$name"; fi
        desc="${dev}  ${size}  ${fstype}"
        [[ -n "$label" ]] && desc="${desc}  [${label}]"
        [[ -n "$mnt" ]] && desc="${desc}  (mounted: ${mnt})"
        ESP_CANDIDATES+=("$dev")
        ESP_CAND_DESC+=("$desc")
    done < <(lsblk -P -o NAME,TYPE,FSTYPE,SIZE,LABEL,UUID,PARTUUID,MOUNTPOINT 2>/dev/null)
    return 0
}

esp_summary() {
    local dev="$1" line size fstype uuid partuuid label mnt disk disk_size disk_model idx=0 n
    [[ -b "$dev" ]] || return 1
    line="$(lsblk -P -o NAME,TYPE,FSTYPE,SIZE,LABEL,UUID,PARTUUID,MOUNTPOINT,PKNAME "$dev" 2>/dev/null | head -1 || true)"
    size="$(_lsblk_field "$line" SIZE)"
    fstype="$(_lsblk_field "$line" FSTYPE)"
    uuid="$(_lsblk_field "$line" UUID)"
    partuuid="$(_lsblk_field "$line" PARTUUID)"
    label="$(_lsblk_field "$line" LABEL)"
    mnt="$(_lsblk_field "$line" MOUNTPOINT)"
    disk="$(_lsblk_field "$line" PKNAME)"
    [[ "$disk" == /dev/* ]] || disk="/dev/$disk"
    local dline
    dline="$(lsblk -d -P -o NAME,SIZE,MODEL "$disk" 2>/dev/null | head -1 || true)"
    disk_size="$(_lsblk_field "$dline" SIZE)"
    disk_model="$(_lsblk_field "$dline" MODEL)"
    idx=-1
    while IFS= read -r n; do
        idx=$((idx + 1))
        [[ "$n" == "$disk" || "$n" == "/dev/$disk" ]] && break
    done < <(lsblk -d -n -o NAME 2>/dev/null)
    local disk_info="HD${idx}: ${disk} (${disk_size:-?}"
    [[ -n "$disk_model" ]] && disk_info="${disk_info}, ${disk_model}"
    disk_info="${disk_info})"
    [[ -n "$label" ]] && size="${size} [${label}]"
    [[ -n "$mnt" ]] && size="${size} (${mnt})"
    trf efi_part_summary "$dev" "${size:-?}" "${fstype:-?}" "${uuid:--}" "$disk_info"
}

# Mount a device read-only or read-write, reusing an existing mount point.
# Returns the directory in global _mounted_dir; appends to MOUNT_DIRS when we
# created the mount ourselves.
_join_root() {
    local rel="$1"
    if [[ "$ROOT_DIR" == "/" || -z "$ROOT_DIR" ]]; then
        printf '%s' "$rel"
    else
        printf '%s%s' "$ROOT_DIR" "$rel"
    fi
}

_mount_dev() {
    local dev="$1" mode="$2" existing tmp opts
    [[ -b "$dev" ]] || { fail "$(trf efi_esp_not_found "$dev")"; return 1; }
    existing="$(findmnt -n -o TARGET --source "$dev" 2>/dev/null | head -1 || true)"
    if [[ -n "$existing" && -d "$existing" ]]; then
        if [[ "$mode" == "rw" ]]; then
            opts="$(findmnt -n -o OPTIONS --source "$dev" 2>/dev/null | head -1 || true)"
            if [[ ",$opts," == *,ro,* ]]; then
                fail "$(trf efi_esp_readonly "$dev" "$existing")"
                return 1
            fi
        fi
        _mounted_dir="$existing"
        return 0
    fi
    tmp="$(mktemp -d /tmp/boot-repair-esp.XXXXXX)"
    mount -o "$mode" "$dev" "$tmp" 2>/dev/null || {
        rmdir "$tmp" 2>/dev/null || true
        fail "$(trf efi_esp_mount_failed "$dev")"
        return 1
    }
    MOUNT_DIRS+=("$tmp")
    _mounted_dir="$tmp"
    return 0
}

esp_cleanup() {
    local i
    for ((i = ${#MOUNT_DIRS[@]} - 1; i >= 0; i--)); do
        umount "${MOUNT_DIRS[$i]}" 2>/dev/null || true
        rmdir "${MOUNT_DIRS[$i]}" 2>/dev/null || true
    done
    MOUNT_DIRS=()
    ESP_DIR=""
    ROOT_DIR=""
    GRUB_CFG=""
    GRUB_DEFAULTS=""
    GRUB_ENV=""
}

# Resolve the actual GRUB menu config reachable from one ESP device.
# On success sets: ESP_DIR, ROOT_DIR, GRUB_CFG, GRUB_DEFAULTS, GRUB_ENV.
esp_resolve_grub() {
    local dev="$1" mode="${2:-ro}" stub="" cfg uuid="" root_dev grub_subdir="/boot/grub"
    local prefix_line grub_dir fs_uuid
    MOUNT_DIRS=()
    ESP_DIR=""
    ROOT_DIR=""
    GRUB_CFG=""
    GRUB_DEFAULTS=""
    GRUB_ENV=""

    _mount_dev "$dev" "$mode" || return 1
    ESP_DIR="$_mounted_dir"

    # Prefer a real menu config directly on the ESP.
    while IFS= read -r -d '' cfg; do
        if grep -qE '^[[:space:]]*(menuentry|submenu)[[:space:]]+' "$cfg" 2>/dev/null; then
            GRUB_CFG="$cfg"
            break
        fi
        [[ -z "$stub" ]] && stub="$cfg"
    done < <(find "$ESP_DIR" -maxdepth 3 -type f \( -name 'grub.cfg' -o -name 'grub2.cfg' \) -print0 2>/dev/null | sort -z)

    if [[ -z "$GRUB_CFG" && -n "$stub" ]]; then
        # Ubuntu/Debian/Fedora ESP stub: follow search.fs_uuid / configfile.
        uuid="$(sed -nE 's/^[[:space:]]*search(\.fs_uuid|--fs-uuid)?[[:space:]]+(-u[[:space:]]+)?([0-9A-Fa-f-]{36}).*/\3/p' "$stub" | head -1 || true)"
        if [[ -z "$uuid" ]]; then
            uuid="$(sed -nE 's/.*[?&]uuid=([0-9A-Fa-f-]{36}).*/\1/p' "$stub" | head -1 || true)"
        fi
        prefix_line="$(grep -E "^[[:space:]]*set prefix=" "$stub" 2>/dev/null | head -1 || true)"
        if [[ "$prefix_line" =~ /boot/grub2? ]]; then
            grub_dir="${BASH_REMATCH[0]}"
        fi
        if [[ -n "$uuid" ]]; then
            root_dev="$(blkid -U "$uuid" 2>/dev/null || true)"
            if [[ -n "$root_dev" && -b "$root_dev" ]]; then
                _mount_dev "$root_dev" "$mode" || return 1
                ROOT_DIR="$_mounted_dir"
                for fs_uuid in "$(_join_root "$grub_dir/grub.cfg")" \
                               "$(_join_root /boot/grub2/grub.cfg)" \
                               "$(_join_root /boot/grub/grub.cfg)"; do
                    if [[ -f "$fs_uuid" ]]; then
                        GRUB_CFG="$fs_uuid"
                        break
                    fi
                done
                local defaults_path env_path
                defaults_path="$(_join_root /etc/default/grub)"
                env_path="$(_join_root "$grub_dir/grubenv")"
                [[ -f "$defaults_path" ]] && GRUB_DEFAULTS="$defaults_path"
                [[ -f "$env_path" ]] && GRUB_ENV="$env_path"
            fi
        fi
    fi

    if [[ -z "$GRUB_CFG" ]]; then
        # A standalone ESP with no GRUB config at all (e.g. systemd-boot only).
        return 1
    fi
    # Leave GRUB_DEFAULTS empty when the target has no /etc/default/grub, so
    # commit writes default/timeout into the target grub.cfg instead of the
    # running system's /etc/default/grub.
    return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    case "${1:-}" in
        list)
            esp_list_candidates
            i=0
            while (( i < ${#ESP_CANDIDATES[@]} )); do
                dev="${ESP_CANDIDATES[$i]}"
                line="$(lsblk -P -o NAME,FSTYPE,SIZE,LABEL,UUID,PARTUUID,MOUNTPOINT "$dev" 2>/dev/null | head -1 || true)"
                printf '%s\t%s\t%s\t%s\t%s\n' "$dev" "${ESP_CAND_DESC[$i]}" \
                    "$(_lsblk_field "$line" MOUNTPOINT)" \
                    "$(_lsblk_field "$line" UUID)" \
                    "$(_lsblk_field "$line" PARTUUID)"
                i=$((i + 1))
            done
            ;;
        summary)
            [[ -n "${2:-}" ]] && esp_summary "$2"
            ;;
        check)
            [[ -n "${2:-}" && -b "${2:-}" ]] || exit 1
            line="$(lsblk -P -o NAME,TYPE,FSTYPE "$2" 2>/dev/null | head -1 || true)"
            [[ "$(_lsblk_field "$line" TYPE)" == "part" ]] && _is_esp_fs "$(_lsblk_field "$line" FSTYPE)"
            ;;
        *) exit 1 ;;
    esac
fi
