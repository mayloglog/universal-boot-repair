#!/bin/bash
# Read-only scanner for boot entries stored on an EFI System Partition.
#
# Usage:
#   efi-scan.sh <device|directory> <entries-file> <partinfo-file>
#
# <device|directory> may be a block device (mounted read-only on a temporary
# directory and unmounted on exit) or an already-mounted directory (useful for
# testing). Nothing on the EFI partition is ever modified.
#
# <entries-file> receives one TSV line per detected boot entry:
#   title \t type \t efi_file \t menu_title \t system_path \t guid \t note
# <partinfo-file> receives KEY=VALUE lines describing the EFI partition itself.
#
# Recognised sources:
#   - EFI/Microsoft/Boot/bootmgfw.efi (+ BCD menu titles via `strings -el`)
#   - EFI/<vendor>/*.efi (GRUB, shim, systemd-boot, rEFInd, ...)
#   - EFI/BOOT/BOOTX64.EFI and BOOTIA32.EFI (UEFI removable fallback)
#   - loader/entries/*.conf (systemd-boot Boot Loader Specification)
#   - EFI/<vendor>/grub.cfg and <esp>/grub.cfg (menuentry titles)
#   - efibootmgr -v entries pointing at this partition's PARTUUID (optional)

set -euo pipefail

DEV_OR_DIR="${1:-}"
ENTRIES_FILE="${2:-}"
PART_FILE="${3:-}"
[[ -n "$DEV_OR_DIR" && -n "$ENTRIES_FILE" && -n "$PART_FILE" ]] || exit 1

_lsblk_field() {
    local line="$1" key="$2"
    if [[ "$line" =~ (^|[[:space:]])${key}=\"([^\"]*)\" ]]; then
        printf '%s' "${BASH_REMATCH[2]}"
    fi
}

_clean() {
    local s="${1//$'\t'/ }"
    s="${s//$'\n'/ }"
    s="${s//$'\r'/ }"
    s="${s//|/}"
    s="${s//!/}"
    printf '%s' "$s"
}

# Each record is emitted through this function so escaping stays consistent.
emit_entry() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$(_clean "$1")" "$(_clean "$2")" "$(_clean "$3")" \
        "$(_clean "$4")" "$(_clean "$5")" "$(_clean "$6")" "$(_clean "$7")" \
        >> "$ENTRIES_FILE"
}

# Guess a human-readable distro/system name from the EFI vendor directory.
vendor_name() {
    case "${1,,}" in
        microsoft)        printf 'Windows Boot Manager' ;;
        ubuntu)           printf 'Ubuntu' ;;
        debian)           printf 'Debian' ;;
        linuxmint|mint)   printf 'Linux Mint' ;;
        fedora)           printf 'Fedora' ;;
        rhel|redhat)      printf 'Red Hat Enterprise Linux' ;;
        centos)           printf 'CentOS' ;;
        rocky)            printf 'Rocky Linux' ;;
        almalinux)        printf 'AlmaLinux' ;;
        arch)             printf 'Arch Linux' ;;
        manjaro)          printf 'Manjaro' ;;
        opensuse|suse)    printf 'openSUSE' ;;
        deepin)           printf 'deepin' ;;
        void)             printf 'Void Linux' ;;
        systemd)          printf 'systemd-boot' ;;
        refind)           printf 'rEFInd' ;;
        boot)             printf 'UEFI removable fallback' ;;
        *)                printf '%s' "$1" ;;
    esac
}

# Return a short description for one EFI binary.
efi_kind() {
    local base="${1,,}"
    case "$base" in
        bootmgfw.efi|bootmgr.efi)  printf 'Windows Boot Manager' ;;
        shim*.efi)                 printf 'Secure Boot shim' ;;
        grub*.efi)                 printf 'GRUB bootloader' ;;
        systemd-bootx64.efi|systemd-bootia32.efi) printf 'systemd-boot' ;;
        refind*.efi)               printf 'rEFInd bootloader' ;;
        bootx64.efi|bootia32.efi)  printf 'UEFI fallback binary' ;;
        mmx64.efi|fbx64.efi)       printf 'Mok manager' ;;
        *)                         printf 'UEFI application' ;;
    esac
}

MOUNT_TMP=""
cleanup() {
    if [[ -n "$MOUNT_TMP" ]]; then
        umount "$MOUNT_TMP" 2>/dev/null || true
        rmdir "$MOUNT_TMP" 2>/dev/null || true
    fi
}
trap cleanup EXIT

ESP_DIR=""
DEV=""
if [[ -b "$DEV_OR_DIR" ]]; then
    DEV="$DEV_OR_DIR"
    # Reuse an existing mount point: Linux refuses to mount the same device
    # read-only while it is already mounted (e.g. /boot/efi). Reading the
    # existing mount is still strictly read-only and avoids umounting it.
    existing="$(findmnt -n -o TARGET --source "$DEV" 2>/dev/null | head -1 || true)"
    if [[ -n "$existing" && -d "$existing" ]]; then
        ESP_DIR="$existing"
    else
        MOUNT_TMP="$(mktemp -d /tmp/boot-repair-efi.XXXXXX)"
        mount -o ro "$DEV" "$MOUNT_TMP" || {
            echo "cannot mount $DEV read-only" >&2
            exit 1
        }
        ESP_DIR="$MOUNT_TMP"
    fi
elif [[ -d "$DEV_OR_DIR" ]]; then
    ESP_DIR="$DEV_OR_DIR"
else
    echo "not a block device or directory: $DEV_OR_DIR" >&2
    exit 1
fi

: > "$ENTRIES_FILE"
: > "$PART_FILE"

PART_NUM=""
PART_SIZE=""
PART_FSTYPE=""
PART_UUID=""
PART_GUID=""
PART_LABEL=""
DISK=""
DISK_SIZE=""
DISK_MODEL=""
DISK_INDEX="HD?"
MOUNT_POINT=""

if [[ -n "$DEV" ]]; then
    line="$(lsblk -P -o NAME,TYPE,FSTYPE,SIZE,LABEL,UUID,PARTUUID,MOUNTPOINT,PKNAME "$DEV" 2>/dev/null | head -1 || true)"
    PART_SIZE="$(_lsblk_field "$line" SIZE)"
    PART_FSTYPE="$(_lsblk_field "$line" FSTYPE)"
    PART_UUID="$(_lsblk_field "$line" UUID)"
    PART_GUID="$(_lsblk_field "$line" PARTUUID)"
    PART_LABEL="$(_lsblk_field "$line" LABEL)"
    MOUNT_POINT="$(_lsblk_field "$line" MOUNTPOINT)"
    DISK="$(_lsblk_field "$line" PKNAME)"
    [[ -n "$DISK" ]] || DISK="$(printf '%s' "$DEV" | sed -E 's/p?[0-9]+$//')"
    [[ "$DISK" == /dev/* ]] || DISK="/dev/$DISK"
    PART_NUM="$(printf '%s' "$DEV" | sed -E 's/.*[^0-9]([0-9]+)$/\1/')"
    dline="$(lsblk -d -P -o NAME,SIZE,MODEL "$DISK" 2>/dev/null | head -1 || true)"
    DISK_SIZE="$(_lsblk_field "$dline" SIZE)"
    DISK_MODEL="$(_lsblk_field "$dline" MODEL)"
    n=0
    while IFS= read -r name; do
        [[ "$name" == "$DISK" || "$name" == "/dev/$DISK" ]] && { DISK_INDEX="HD$n"; break; }
        n=$((n + 1))
    done < <(lsblk -d -n -o NAME 2>/dev/null)
fi

PART_INFO="${PART_NUM:-?}: ${PART_FSTYPE:-unknown} ${PART_SIZE:-?}"
[[ -n "$PART_LABEL" ]] && PART_INFO="${PART_INFO} [${PART_LABEL}]"
[[ -n "$PART_UUID" ]] && PART_INFO="${PART_INFO} UUID=${PART_UUID}"
DISK_INFO="${DISK_INDEX}: ${DISK:-$ESP_DIR} (${DISK_SIZE:-?}"
[[ -n "$DISK_MODEL" ]] && DISK_INFO="${DISK_INFO}, ${DISK_MODEL}"
DISK_INFO="${DISK_INFO})"

{
    printf 'DEV=%s\n' "${DEV:-$ESP_DIR}"
    printf 'SIZE=%s\n' "${PART_SIZE:-?}"
    printf 'FSTYPE=%s\n' "${PART_FSTYPE:-unknown}"
    printf 'UUID=%s\n' "${PART_UUID:--}"
    printf 'PARTUUID=%s\n' "${PART_GUID:--}"
    printf 'LABEL=%s\n' "${PART_LABEL:--}"
    printf 'DISK=%s\n' "${DISK:--}"
    printf 'DISK_INFO=%s\n' "$DISK_INFO"
    printf 'PART_INFO=%s\n' "$PART_INFO"
    printf 'ESP_DIR=%s\n' "$ESP_DIR"
} > "$PART_FILE"

# 1) Windows Boot Manager + BCD menu titles (read-only strings extraction).
WIN_EFI="$ESP_DIR/EFI/Microsoft/Boot/bootmgfw.efi"
if [[ -f "$WIN_EFI" ]]; then
    bcd="$ESP_DIR/EFI/Microsoft/Boot/BCD"
    win_title="Windows Boot Manager"
    if [[ -f "$bcd" ]] && command -v strings >/dev/null 2>&1; then
        cand="$(strings -el "$bcd" 2>/dev/null | grep -iE '^Windows (10|11|8|7|Vista|Server|PE)' | head -1 || true)"
        [[ -n "$cand" ]] && win_title="$cand"
    fi
    emit_entry "$win_title" "Windows Boot Manager" "EFI/Microsoft/Boot/bootmgfw.efi" \
        "$win_title" '\WINDOWS' "${PART_GUID:--}" "BCD: EFI/Microsoft/Boot/BCD"
fi

# 2) All EFI applications under EFI/<vendor>/.
if [[ -d "$ESP_DIR/EFI" ]]; then
    while IFS= read -r -d '' efi; do
        rel="${efi#"$ESP_DIR/"}"
        vendor="${rel#EFI/}"
        vendor="${vendor%%/*}"
        base="${efi##*/}"
        [[ "${base,,}" == "bootmgfw.efi" ]] && continue
        # Skip Mok manager / memory test helper binaries to keep the list clean.
        case "${base,,}" in mmx64.efi|fbx64.efi|memtest86*.efi) continue ;; esac
        title="$(vendor_name "$vendor")"
        note=""
        if [[ "${base,,}" == shim*.efi ]]; then
            title="$title (Secure Boot)"
            note="shim loader"
        fi
        if [[ "$vendor" == "BOOT" ]]; then
            title="UEFI removable fallback (BOOTX64.EFI)"
            note="firmware default path"
        fi
        emit_entry "$title" "$(efi_kind "$base")" "$rel" "$title" \
            "\\EFI\\$vendor" "${PART_GUID:--}" "$note"
    done < <(find "$ESP_DIR/EFI" -type f -iname '*.efi' -print0 2>/dev/null | sort -z)
fi

# 3) systemd-boot Boot Loader Specification entries.
if [[ -d "$ESP_DIR/loader/entries" ]]; then
    while IFS= read -r -d '' conf; do
        rel="${conf#"$ESP_DIR/"}"
        title="$(sed -nE 's/^[[:space:]]*title[[:space:]]+//p' "$conf" | head -1 || true)"
        linux="$(sed -nE 's/^[[:space:]]*linux[[:space:]]+//p' "$conf" | head -1 || true)"
        efi_line="$(sed -nE 's/^[[:space:]]*efi[[:space:]]+//p' "$conf" | head -1 || true)"
        [[ -n "$title" ]] || title="${rel##*/}"
        path="${efi_line:-${linux:-$rel}}"
        emit_entry "$title" "systemd-boot entry" "$path" "$title" "$rel" \
            "${PART_GUID:--}" "Boot Loader Specification"
    done < <(find "$ESP_DIR/loader/entries" -type f -name '*.conf' -print0 2>/dev/null | sort -z)
fi

# 4) GRUB menu titles found on the ESP itself.
while IFS= read -r -d '' cfg; do
    rel="${cfg#"$ESP_DIR/"}"
    while IFS= read -r title; do
        [[ -n "$title" ]] || continue
        emit_entry "$title" "GRUB menuentry" "$rel" "$title" "$rel" \
            "${PART_GUID:--}" "menuentry in $rel"
    done < <(sed -nE "s/^[[:space:]]*menuentry[[:space:]]+'([^']+)'.*/\1/p; s/^[[:space:]]*menuentry[[:space:]]+\"([^\"]+)\".*/\1/p" "$cfg" 2>/dev/null || true)
done < <(find "$ESP_DIR" -maxdepth 3 -type f -name 'grub.cfg' -print0 2>/dev/null | sort -z)

# 5) Firmware NVRAM entries pointing at this partition (best effort, optional).
if [[ -n "$DEV" && -n "$PART_GUID" ]] && command -v efibootmgr >/dev/null 2>&1; then
    out="$(efibootmgr -v 2>/dev/null || true)"
    while IFS= read -r line; do
        [[ "$line" =~ ^Boot([0-9A-F]{4})\*?[[:space:]]+(.*)$ ]] || continue
        num="${BASH_REMATCH[1]}"
        rest="${BASH_REMATCH[2]}"
        [[ "$rest" == *"PARTUUID=$PART_GUID"* ]] || continue
        label="${rest%%(*}"
        label="${label%%\;*}"
        label="${label//$(printf '\r')/}"
        [[ -n "$label" ]] || continue
        emit_entry "UEFI: $label" "Firmware NVRAM entry" "Boot${num}" "$label" \
            "PARTUUID=$PART_GUID" "$PART_GUID" "efibootmgr Boot${num}"
    done <<< "$out"
fi

exit 0
