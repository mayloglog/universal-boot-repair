#!/bin/bash
# Rebuild lost Linux EFI boot loaders and UEFI NVRAM boot entries.
#
# Designed to run both from an installed Linux system and from a LiveCD
# environment (where the target EFI partition / Linux root are not mounted).
#
# Usage:
#   efi-rebuild.sh sources
#   efi-rebuild.sh rebuild --esp-dev /dev/nvme0n1p1 \
#       --source iso --source-path /path/to/linux.iso [--label NAME]
#   efi-rebuild.sh rebuild --esp-dev /dev/nvme0n1p1 \
#       --source efi --source-path /path/to/EFI [--label NAME]
#       [--esp-mount DIR] [--root DIR] [--no-nvram] [--no-removable]
#
# Source types:
#   iso : a Linux installation / LiveCD ISO; EFI/BOOT/BOOTX64.EFI (or the
#         vendor EFI loader) is extracted from the image.
#   efi : an existing EFI directory or .efi file on another disk / partition /
#         backup (e.g. another installed system or an efi-disabled backup).
#
# No existing ESP file is deleted: the fallback EFI/BOOT/BOOTX64.EFI is only
# overwritten after being saved as .ubr-bak-<timestamp>.

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"

ESP_DEV=""
ESP_MOUNT=""
ROOT_DIR=""
SOURCE_TYPE=""
SOURCE_PATH=""
LABEL=""
WANT_NVRAM=1
WANT_REMOVABLE=1
MOUNTED_ESP=0
MOUNTED_ISO=""
TMP_WORK=""

fail() { printf '%s\n' "$*" >&2; exit 1; }
out()  { printf '%s\n' "$*"; }

cleanup() {
    if [[ -n "$MOUNTED_ISO" ]]; then
        umount "$MOUNTED_ISO" >/dev/null 2>&1 || true
    fi
    if (( MOUNTED_ESP )) && [[ -n "$ESP_MOUNT" ]]; then
        umount "$ESP_MOUNT" >/dev/null 2>&1 || true
        rmdir "$ESP_MOUNT" >/dev/null 2>&1 || true
    fi
    if [[ -n "$TMP_WORK" ]]; then
        rm -rf "$TMP_WORK"
    fi
    return 0
}
trap cleanup EXIT

# ---------- source discovery ----------

cmd_sources() {
    local f d dev mnt cand found=0 label
    local -A seen=()

    has_efi() {
        find "$1" -maxdepth 3 -type f -iname '*.efi' -print -quit 2>/dev/null | grep -q .
    }
    emit_efi() {
        local path="$1" desc="$2"
        [[ -n "${seen[$path]:-}" ]] && return 0
        seen["$path"]=1
        out "$(printf 'efi\t%s\t%s' "$path" "$desc")"
        found=1
    }

    # 1) LiveCD / running system EFI trees (highest priority default source).
    for cand in /run/archiso/bootmnt/EFI /boot/efi/EFI /boot/EFI /efi/EFI; do
        [[ -d "$cand" ]] || continue
        has_efi "$cand" && emit_efi "$cand" "EFI: $cand (current system / LiveCD)"
    done
    while IFS= read -r -d '' d; do
        has_efi "$d" && emit_efi "$d" "EFI: $d (mounted media)"
    done < <(timeout 5 find /run/media /media /mnt -maxdepth 3 -type d -iname 'EFI' -print0 2>/dev/null | head -z -n 30 || true)

    # 2) EFI trees inside universal-boot-repair backups (bounded scan).
    while IFS= read -r -d '' d; do
        has_efi "$d" && emit_efi "$d" "Backup EFI: $d"
    done < <(timeout 1 find /media /mnt /run/media /home /var /opt \
        -maxdepth 6 -type d -path '*/universal-boot-repair/efi-disabled/*' -print0 2>/dev/null | head -z -n 20 || true)

    # 3) EFI on other mounted or unmounted FAT partitions.
    if command -v blkid >/dev/null 2>&1; then
        while IFS= read -r dev; do
            [[ -n "$dev" ]] || continue
            mnt="$(findmnt -S "$dev" -n -o TARGET 2>/dev/null | head -n1 || true)"
            if [[ -n "$mnt" ]]; then
                cand="$mnt/EFI"
                [[ -d "$cand" ]] || continue
                has_efi "$cand" && emit_efi "$cand" "EFI on $dev ($mnt)"
            else
                TMP_WORK="$(mktemp -d)"
                if mount -o ro "$dev" "$TMP_WORK" >/dev/null 2>&1; then
                    if find "$TMP_WORK/EFI" -maxdepth 3 -type f -iname '*.efi' -print -quit 2>/dev/null | grep -q .; then
                        # User can pass the device to --source-path; we list it directly.
                        emit_efi "$dev" "EFI partition $dev (not mounted)"
                    fi
                    umount "$TMP_WORK" >/dev/null 2>&1 || true
                fi
                rm -rf "$TMP_WORK"; TMP_WORK=""
            fi
        done < <(blkid -t TYPE=vfat -o device 2>/dev/null | sort -u || true)
    fi

    # 4) ISO images last: the user picks these explicitly when no usable EFI exists.
    while IFS= read -r -d '' f; do
        out "$(printf 'iso\t%s\tISO: %s' "$f" "${f##*/}")"
        found=1
    done < <(timeout 5 find /media /mnt /run/media /home /opt /tmp \
        -maxdepth 4 -type f -iname '*.iso' -print0 2>/dev/null | head -z -n 30 || true)

    (( found )) || out "$(tr efi_rebuild_no_sources)"
}

# ---------- helpers ----------

ensure_esp() {
    if [[ -n "$ESP_MOUNT" ]]; then
        [[ -d "$ESP_MOUNT" ]] || fail "$(trf efi_rebuild_bad_dir "$ESP_MOUNT")"
        return 0
    fi
    [[ -n "$ESP_DEV" ]] || fail "$(tr efi_rebuild_no_esp)"
    [[ -b "$ESP_DEV" ]] || fail "$(trf efi_rebuild_bad_esp "$ESP_DEV")"
    local mnt
    mnt="$(findmnt -S "$ESP_DEV" -n -o TARGET 2>/dev/null | head -n1 || true)"
    if [[ -n "$mnt" && -d "$mnt" ]]; then
        ESP_MOUNT="$mnt"
        return 0
    fi
    TMP_WORK="$(mktemp -d)"
    ESP_MOUNT="$TMP_WORK/esp"
    mkdir -p "$ESP_MOUNT"
    mount "$ESP_DEV" "$ESP_MOUNT" >/dev/null 2>&1 || \
        fail "$(trf efi_rebuild_mount_failed "$ESP_DEV")"
    MOUNTED_ESP=1
}

# Copy a source file into the staging tree and verify checksum.
stage_copy() {
    local src="$1" dst="$2" sha1 sha2
    mkdir -p "$(dirname "$dst")"
    cp --preserve=timestamps "$src" "$dst" || fail "$(trf efi_rebuild_copy_failed "$src")"
    sha1="$(sha256sum "$src" | awk '{print $1}')"
    sha2="$(sha256sum "$dst" | awk '{print $1}')"
    [[ "$sha1" == "$sha2" ]] || fail "$(trf efi_rebuild_copy_failed "$src")"
}

# Pick the primary .efi loader from a directory (GRUB preferred over shim).
pick_loader() {
    local d="$1" n
    # BOOTX64.EFI / shim are preferred: they work with Secure Boot enabled.
    for n in BOOTX64.EFI bootx64.efi shimx64.efi SHIMX64.EFI grubx64.efi GRUBX64.EFI; do
        [[ -f "$d/$n" ]] && { printf '%s' "$n"; return 0; }
    done
    while IFS= read -r -d '' n; do
        printf '%s' "${n##*/}"; return 0
    done < <(find "$d" -maxdepth 1 -type f -iname '*.efi' -print0 2>/dev/null || true)
    return 1
}

# ---------- source collection ----------

STAGE=""
STAGE_EFI=""

prepare_iso() {
    local iso="$1" root="" vendor="" ld="" f
    [[ -f "$iso" ]] || fail "$(trf efi_rebuild_bad_source "$iso")"
    [[ -n "$TMP_WORK" ]] || TMP_WORK="$(mktemp -d)"
    MOUNTED_ISO="$TMP_WORK/iso"
    mkdir -p "$MOUNTED_ISO"
    mount -o loop,ro "$iso" "$MOUNTED_ISO" >/dev/null 2>&1 || \
        fail "$(trf efi_rebuild_mount_failed "$iso")"
    STAGE="$TMP_WORK/stage"
    mkdir -p "$STAGE"

    # Prefer EFI/BOOT/BOOTX64.EFI (works on most UEFI systems), otherwise the
    # first vendor loader on the image.
    if [[ -d "$MOUNTED_ISO/EFI/BOOT" ]] && ld="$(pick_loader "$MOUNTED_ISO/EFI/BOOT")"; then
        vendor="BOOT"
    else
        for root in "$MOUNTED_ISO"/EFI/*; do
            [[ -d "$root" ]] || continue
            if ld="$(pick_loader "$root")"; then
                vendor="${root##*/}"
                break
            fi
        done
    fi
    [[ -n "${ld:-}" ]] || fail "$(tr efi_rebuild_no_efi_in_source)"

    local src_dir="$MOUNTED_ISO/EFI/$vendor"
    local dst_dir="$STAGE/EFI/$vendor"
    while IFS= read -r -d '' f; do
        stage_copy "$f" "$dst_dir/${f##*/}"
    done < <(find "$src_dir" -maxdepth 1 -type f \( -iname '*.efi' -o -iname '*.csv' -o -iname 'grub.cfg' \) -print0 2>/dev/null || true)
    STAGE_EFI="$STAGE/EFI/$vendor"
    out "$(trf efi_rebuild_source_efi "$vendor/$ld")"
}

prepare_efi() {
    local path="$1" src_dir="" ld=""
    [[ -n "$TMP_WORK" ]] || TMP_WORK="$(mktemp -d)"
    if [[ -f "$path" ]]; then
        src_dir="$(dirname "$path")"
    elif [[ -d "$path" ]]; then
        src_dir="$path"
        if [[ -d "$path/EFI" ]]; then
            src_dir="$path/EFI"
        fi
    elif [[ -b "$path" ]]; then
        [[ -n "$TMP_WORK" ]] || TMP_WORK="$(mktemp -d)"
        MOUNTED_ISO="$TMP_WORK/src"
        mkdir -p "$MOUNTED_ISO"
        mount -o ro "$path" "$MOUNTED_ISO" >/dev/null 2>&1 || \
            fail "$(trf efi_rebuild_mount_failed "$path")"
        src_dir="$MOUNTED_ISO/EFI"
    else
        fail "$(trf efi_rebuild_bad_source "$path")"
    fi
    [[ -d "$src_dir" ]] || fail "$(tr efi_rebuild_no_efi_in_source)"

    STAGE="$TMP_WORK/stage"
    mkdir -p "$STAGE"

    # Layout A: src_dir contains EFI/<vendor>/* subdirectories.
    local sub="" any=0
    for sub in "$src_dir"/*; do
        [[ -d "$sub" ]] || continue
        if ld="$(pick_loader "$sub")"; then
            local dst="$STAGE/EFI/${sub##*/}"
            local f
            while IFS= read -r -d '' f; do
                stage_copy "$f" "$dst/${f##*/}"
            done < <(find "$sub" -maxdepth 1 -type f \( -iname '*.efi' -o -iname '*.csv' -o -iname 'grub.cfg' \) -print0 2>/dev/null || true)
            [[ -n "$STAGE_EFI" ]] || STAGE_EFI="$dst"
            any=1
        fi
    done
    # Layout B: src_dir itself is an EFI/<vendor> directory with .efi files.
    if (( ! any )); then
        ld="$(pick_loader "$src_dir")" || fail "$(tr efi_rebuild_no_efi_in_source)"
        local vendor="${src_dir##*/}"
        [[ "${vendor,,}" == "efi" ]] && vendor="$LABEL"
        local dst="$STAGE/EFI/$vendor" f
        while IFS= read -r -d '' f; do
            stage_copy "$f" "$dst/${f##*/}"
        done < <(find "$src_dir" -maxdepth 1 -type f \( -iname '*.efi' -o -iname '*.csv' -o -iname 'grub.cfg' \) -print0 2>/dev/null || true)
        STAGE_EFI="$dst"
    fi
    out "$(trf efi_rebuild_source_efi "${STAGE_EFI#"$STAGE/"}")"
}

# ---------- NVRAM ----------

create_nvram() {
    local loader="$1" dev disk part rc pair existing=""
    command -v efibootmgr >/dev/null 2>&1 || { out "$(tr efi_bm_no_tool)"; return 0; }
    [[ -d /sys/firmware/efi ]] || { out "$(tr efi_bm_not_efi)"; return 0; }
    disk="$(lsblk -no PKNAME "$ESP_DEV" 2>/dev/null | head -n1 || true)"
    part="$(lsblk -no PARTN "$ESP_DEV" 2>/dev/null | head -n1 || true)"
    [[ -n "$disk" && -n "$part" ]] || fail "$(trf efi_rebuild_bad_esp "$ESP_DEV")"
    local efi_path="\\EFI\\${LABEL}\\${loader}"
    while IFS= read -r pair; do
        if [[ "$pair" == *"$efi_path"* ]]; then
            existing="${pair%%[[:space:]]*}"
            break
        fi
    done < <(efibootmgr -v 2>/dev/null | grep -E '^Boot[0-9A-Fa-f]{4}\*?[[:space:]]' | cut -f1,2 || true)
    if [[ -n "$existing" ]]; then
        out "$(trf efi_rebuild_nvram_exists "$existing")"
        return 0
    fi
    local err=""
    if ! err="$(efibootmgr -c -d "/dev/$disk" -p "$part" -L "$LABEL" -l "$efi_path" 2>&1)"; then
        fail "$(tr efi_rebuild_nvram_failed)${err:+：$err}"
    fi
    out "$(trf efi_rebuild_nvram_ok "$LABEL" "$efi_path")"
}

# ---------- optional GRUB reinstall inside mounted target root ----------

reinstall_grub() {
    local efi_target=""
    command -v chroot >/dev/null 2>&1 || { out "$(tr efi_rebuild_no_chroot)"; return 0; }
    [[ -d "$ROOT_DIR/boot" ]] || { out "$(trf efi_rebuild_bad_root "$ROOT_DIR")"; return 0; }
    local b
    if [[ -z "$(find "$ROOT_DIR/boot" -maxdepth 1 -type f -iname 'vmlinuz*' -print -quit 2>/dev/null)" ]]; then
        efi_target="/boot"
    else
        efi_target="/boot/efi"
        mkdir -p "$ROOT_DIR/boot/efi"
    fi
    local -a mounted=()
    for b in dev proc sys; do
        if mount --bind "/$b" "$ROOT_DIR/$b" 2>/dev/null; then
            mounted+=("$ROOT_DIR/$b")
        fi
    done
    if [[ "$efi_target" == "/boot" ]]; then
        mount --bind "$ESP_MOUNT" "$ROOT_DIR/boot" 2>/dev/null && mounted+=("$ROOT_DIR/boot") || true
    else
        mount --bind "$ESP_MOUNT" "$ROOT_DIR/boot/efi" 2>/dev/null && mounted+=("$ROOT_DIR/boot/efi") || true
    fi
    local rc=0
    chroot "$ROOT_DIR" grub-install --target=x86_64-efi \
        --efi-directory="$efi_target" --bootloader-id="$LABEL" --removable >/dev/null 2>&1 || rc=1
    if (( rc == 0 )); then
        chroot "$ROOT_DIR" grub-mkconfig -o "$efi_target/grub/grub.cfg" >/dev/null 2>&1 || rc=1
    fi
    for ((b = ${#mounted[@]} - 1; b >= 0; b--)); do
        umount "${mounted[$b]}" >/dev/null 2>&1 || true
    done
    (( rc == 0 )) || fail "$(tr efi_rebuild_grub_failed)"
    out "$(tr efi_rebuild_grub_ok)"
}

# ---------- main rebuild ----------

cmd_rebuild() {
    while (( $# > 0 )); do
        case "$1" in
            --esp-dev)     ESP_DEV="${2:-}"; shift 2 ;;
            --esp-mount)   ESP_MOUNT="${2:-}"; shift 2 ;;
            --root)        ROOT_DIR="${2:-}"; shift 2 ;;
            --source)      SOURCE_TYPE="${2:-}"; shift 2 ;;
            --source-path) SOURCE_PATH="${2:-}"; shift 2 ;;
            --label)       LABEL="${2:-}"; shift 2 ;;
            --no-nvram)    WANT_NVRAM=0; shift ;;
            --no-removable) WANT_REMOVABLE=0; shift ;;
            *) fail "$(tr efi_rebuild_bad_args)" ;;
        esac
    done
    [[ -n "$SOURCE_TYPE" && -n "$SOURCE_PATH" ]] || fail "$(tr efi_rebuild_bad_args)"
    ensure_esp
    [[ -d "$ESP_MOUNT/EFI" ]] || mkdir -p "$ESP_MOUNT/EFI"

    case "$SOURCE_TYPE" in
        iso) prepare_iso "$SOURCE_PATH" ;;
        efi) prepare_efi "$SOURCE_PATH" ;;
        *)   fail "$(tr efi_rebuild_bad_args)" ;;
    esac
    [[ -n "$LABEL" ]] || LABEL="linux"
    # Keep the label FAT/Firmware friendly.
    LABEL="${LABEL//[^A-Za-z0-9._-]/}"

    local f dst primary="" n
    for f in "$STAGE_EFI"/*; do
        [[ -f "$f" ]] || continue
        dst="$ESP_MOUNT/EFI/$LABEL/${f##*/}"
        stage_copy "$f" "$dst"
    done
    primary="$(pick_loader "$ESP_MOUNT/EFI/$LABEL")" || fail "$(tr efi_rebuild_no_efi_in_source)"

    if (( WANT_REMOVABLE )); then
        local fb="$ESP_MOUNT/EFI/BOOT/BOOTX64.EFI" bak=""
        mkdir -p "$ESP_MOUNT/EFI/BOOT"
        if [[ -f "$fb" ]]; then
            bak="$ESP_MOUNT/EFI/BOOT/BOOTX64.EFI.ubr-bak-$(date +%Y%m%d-%H%M%S)"
            cp --preserve=timestamps "$fb" "$bak"
        fi
        stage_copy "$ESP_MOUNT/EFI/$LABEL/$primary" "$fb"
        [[ -z "$bak" ]] || out "$(trf efi_rebuild_fallback_backup "${bak#"$ESP_MOUNT/"}")"
        out "$(trf efi_rebuild_fallback_ok "EFI/BOOT/BOOTX64.EFI")"
    fi

    if [[ -n "$ROOT_DIR" && -d "$ROOT_DIR" ]]; then
        reinstall_grub
    fi
    if (( WANT_NVRAM )); then
        create_nvram "$primary"
    fi
    sync
    out "$(trf efi_rebuild_done "$ESP_MOUNT" "$LABEL" "$primary")"
}

case "${1:-}" in
    sources)  cmd_sources ;;
    rebuild)  shift; cmd_rebuild "$@" ;;
    *)        fail "$(tr efi_rebuild_bad_args)" ;;
esac
