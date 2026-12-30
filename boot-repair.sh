#!/bin/bash
# arch-mini-boot-repair (DRAFT)
#
# Reinstall GRUB for an already-installed Arch/Manjaro system from an
# arch-mini Live ISO. Does NOT touch /etc/default/grub, mkinitcpio, users,
# sudoers, network or the package set: it only writes the bootloader and
# regenerates grub.cfg.
#
# GUI: shell + zenity when available; automatically falls back to plain
# terminal prompts when zenity or DISPLAY is absent (no extra dependency
# required for headless / SSH sessions).
#
# Scope of this draft:
#   - Supported: UEFI (FAT32 ESP at /boot/efi or /boot) and BIOS/Legacy
#     (MBR or GPT with bios_grub, created after confirmation).
#   - Not supported yet: LUKS unlock, Btrfs subvolume discovery, systemd-boot,
#     Windows BCD repair. Mount the target root (and ESP) manually first.
#
# Usage:
#   boot-repair.sh [--root /mnt] [--mode auto|uefi|bios] [--disk /dev/sdX]
#                  [--yes] [--dry-run]
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/grub-common.sh
source "$SCRIPT_DIR/lib/grub-common.sh"

ROOT="/mnt"
MODE=""
BOOT_DISK=""
ASSUME_YES=0
DRY_RUN=0
HAVE_ZENITY=0

log()   { printf '[boot-repair] %s\n' "$*"; }
die()   { printf '[boot-repair] ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

  --root DIR       Mount point of the installed system's / (default: /mnt)
  --mode MODE      uefi | bios | auto (default: interactive / auto)
  --disk DEV       Target disk for BIOS mode (default: derived from root)
  --yes            Skip interactive confirmations
  --dry-run        Print the planned actions without writing anything
  -h, --help       Show this help

Run from a booted arch-mini Live ISO as root. Mount the installed system
first, e.g.:
  mount /dev/nvme0n1p2 /mnt
  mount /dev/nvme0n1p1 /mnt/boot/efi   # UEFI: FAT32 ESP
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --root)    ROOT="${2:-}"; shift 2 ;;
        --mode)    MODE="${2:-}"; shift 2 ;;
        --disk)    BOOT_DISK="${2:-}"; shift 2 ;;
        --yes)     ASSUME_YES=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1 (try --help)" ;;
    esac
done

if [[ -n "${DISPLAY:-}" ]] && command -v zenity >/dev/null 2>&1; then
    HAVE_ZENITY=1
fi

ui_info() {
    if (( HAVE_ZENITY )); then
        zenity --info --title="Boot Repair" --text="$*" 2>/dev/null || true
    else
        log "$*"
    fi
}
ui_error() {
    if (( HAVE_ZENITY )); then
        zenity --error --title="Boot Repair" --text="$*" 2>/dev/null || true
    fi
    printf '[boot-repair] ERROR: %s\n' "$*" >&2
}
ui_confirm() {
    if (( ASSUME_YES )); then return 0; fi
    if (( HAVE_ZENITY )); then
        zenity --question --title="Boot Repair" --text="$1" 2>/dev/null
    else
        local ans
        read -r -p "$1 [y/N] " ans || true
        [[ "$ans" == y || "$ans" == Y || "$ans" == yes || "$ans" == YES ]]
    fi
}
ui_choose_mode() {
    if [[ -n "$MODE" ]]; then
        [[ "$MODE" == uefi || "$MODE" == bios || "$MODE" == auto ]] || die "invalid --mode: $MODE"
        printf '%s\n' "$MODE"
        return 0
    fi
    if (( HAVE_ZENITY )); then
        zenity --list --title="Boot Repair" --text="Select bootloader mode" \
            --column="Mode" --column="Description" --hide-column=1 \
            FALSE "uefi" "UEFI (FAT32 ESP)" \
            FALSE "bios" "BIOS / Legacy (MBR or GPT)" 2>/dev/null || true
    elif (( ! ASSUME_YES )); then
        local ans
        read -r -p "Bootloader mode [uefi/bios] (default: uefi): " ans || true
        case "$ans" in
            bios|BIOS) printf 'bios\n' ;;
            *)         printf 'uefi\n' ;;
        esac
    else
        printf 'uefi\n'
    fi
}
ui_choose_disk() {
    if [[ -n "$BOOT_DISK" ]]; then
        printf '%s\n' "$BOOT_DISK"
        return 0
    fi
    local guessed=""
    guessed="$(disk_of_path "$ROOT" 2>/dev/null || true)"
    if (( HAVE_ZENITY )); then
        local choice name size model
        local -a rows=()
        while read -r name size model; do
            [[ -n "$name" ]] && rows+=(FALSE "/dev/$name" "$size" "$model")
        done < <(lsblk -dno NAME,SIZE,MODEL 2>/dev/null)
        if (( ${#rows[@]} > 0 )); then
            choice="$(zenity --list --title="Boot Repair" \
                --text="Select the disk for BIOS GRUB" \
                --column="Install" --column="Disk" --column="Size" --column="Model" \
                --hide-column=1 "${rows[@]}" 2>/dev/null || true)"
            if [[ -n "$choice" ]]; then
                printf '%s\n' "$choice"
                return 0
            fi
        fi
    elif (( ! ASSUME_YES )); then
        local ans
        read -r -p "Target disk for BIOS GRUB [${guessed:-/dev/sdX}]: " ans || true
        [[ -n "$ans" ]] && { printf '%s\n' "$ans"; return 0; }
    fi
    [[ -n "$guessed" ]] || die "cannot determine BIOS target disk; pass --disk /dev/sdX"
    printf '%s\n' "$guessed"
}

# ---------- preflight ----------
(( EUID == 0 )) || die "must be run as root (from the Live ISO)"
[[ -d "$ROOT" ]] || die "root mount point not found: $ROOT"
[[ -f "$ROOT/etc/fstab" ]] || die "$ROOT/etc/fstab not found; mount the installed system's root at $ROOT first"
[[ -d "$ROOT/boot" ]] || die "$ROOT/boot not found"
command -v arch-chroot >/dev/null || die "arch-chroot missing (boot from an arch-mini Live ISO)"
command -v findmnt >/dev/null || die "findmnt missing"
command -v parted >/dev/null || die "parted missing (pacman -S parted)"

chosen_mode="$(ui_choose_mode)"
if [[ "$chosen_mode" == auto ]]; then
    if [[ -d /sys/firmware/efi ]]; then chosen_mode="uefi"; else chosen_mode="bios"; fi
fi

log "target root: $ROOT"
log "mode: $chosen_mode"

if [[ "$chosen_mode" == uefi ]]; then
    if ! esp="$(esp_chroot_dir "$ROOT")"; then
        die "no FAT32 ESP mounted at $ROOT/boot/efi or $ROOT/boot; mount it first (e.g. mount /dev/sda1 $ROOT/boot/efi)"
    fi
    log "ESP: ${ROOT}${esp} (in target: $esp)"
    if (( DRY_RUN )); then
        log "[dry-run] arch-chroot $ROOT: grub-install --target=x86_64-efi --efi-directory=$esp --removable --recheck"
        log "[dry-run] arch-chroot $ROOT: grub-mkconfig -o /boot/grub/grub.cfg"
        exit 0
    fi
    ui_confirm "Reinstall UEFI GRUB on ${ROOT}${esp}? Existing EFI/BOOT/BOOTX64.EFI will be overwritten." || die "cancelled by user"
    install_grub_uefi "$ROOT"
    ui_info "UEFI GRUB reinstalled successfully ($esp). You can reboot now."

elif [[ "$chosen_mode" == bios ]]; then
    BOOT_DISK="$(ui_choose_disk)"
    [[ -b "$BOOT_DISK" ]] || die "not a block device: $BOOT_DISK"
    log "BIOS target disk: $BOOT_DISK"
    PTTYPE="$(blkid -p -s PTTYPE -o value "$BOOT_DISK" 2>/dev/null || true)"
    NEED_BIOS_GRUB=0
    if [[ "$PTTYPE" == "gpt" ]] && ! parted -s "$BOOT_DISK" print 2>/dev/null | grep -qi 'bios_grub'; then
        NEED_BIOS_GRUB=1
    fi
    if (( DRY_RUN )); then
        if (( NEED_BIOS_GRUB )); then
            log "[dry-run] create bios_grub partition on $BOOT_DISK"
        fi
        log "[dry-run] arch-chroot $ROOT: grub-install --target=i386-pc --recheck $BOOT_DISK"
        log "[dry-run] arch-chroot $ROOT: grub-mkconfig -o /boot/grub/grub.cfg"
        exit 0
    fi
    ui_confirm "Reinstall BIOS GRUB on $BOOT_DISK? The MBR / BIOS Boot Partition will be overwritten." || die "cancelled by user"
    if (( NEED_BIOS_GRUB )); then
        ui_confirm "GPT disk $BOOT_DISK has no bios_grub partition. Create one in the leading free space? This modifies the partition table." || die "cancelled by user"
        ensure_bios_grub "$BOOT_DISK"
    fi
    install_grub_bios "$ROOT" "$BOOT_DISK"
    ui_info "BIOS GRUB reinstalled successfully on $BOOT_DISK. You can reboot now."
else
    die "unsupported mode: $chosen_mode"
fi
