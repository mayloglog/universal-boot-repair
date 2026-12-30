#!/bin/bash
# universal-boot-repair (DRAFT, Arch / Manjaro support first)
#
# Reinstall GRUB or complete the GRUB menu for an already-installed
# Arch/Manjaro system on another disk. Runs from ANY Linux environment
# (Live ISO or an installed system): automatically elevates via pkexec/sudo,
# lets the user pick EFI, root, /boot and /home partitions in a GUI (yad or
# zenity fallback) or on the terminal, mounts them under a temporary root,
# chroots in, writes/updates GRUB and unmounts everything on exit.
#
# Refuses to touch partitions that the currently running system is using.
# Does NOT touch mkinitcpio, users, sudoers, network or the package set.
# GRUB_DISABLE_OS_PROBER is enabled only for one grub-mkconfig run and restored.
#
# Scope of this draft: Arch / Manjaro only. LUKS unlock, Btrfs subvolume
# discovery, LVM, systemd-boot and Windows BCD repair are not supported yet.
#
# Usage:
#   boot-repair.sh                         # GUI / CLI partition picker
#   boot-repair.sh --root /mnt --mode uefi # partitions already mounted
#   boot-repair.sh --dry-run               # print plan without writing
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Works both from a source checkout (./lib) and from the installed package
# (/usr/share/boot-repair/lib).
LIB_DIR="$SCRIPT_DIR/lib"
if [[ ! -d "$LIB_DIR" ]]; then
    LIB_DIR="/usr/share/boot-repair/lib"
fi
if [[ ! -d "$LIB_DIR" ]]; then
    printf '[boot-repair] ERROR: library directory not found (tried %s and /usr/share/boot-repair/lib)\n' "$SCRIPT_DIR/lib" >&2
    exit 1
fi
# shellcheck source=lib/grub-common.sh
source "$LIB_DIR/grub-common.sh"
# shellcheck source=lib/partition-ui.sh
source "$LIB_DIR/partition-ui.sh"

DEFAULT_TARGET="/mnt/boot-repair-target"
ROOT=""
OPT_MODE=""
OPT_ACTION=""
BOOT_DISK=""
OPT_ESP=""
OPT_BOOT=""
OPT_HOME=""
ASSUME_YES=0
DRY_RUN=0
UI_BACKEND="cli"

log()   { printf '[boot-repair] %s\n' "$*"; }
die()   { printf '[boot-repair] ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Default (no --root): open the partition picker, mount selected partitions,
repair GRUB, then unmount everything.

  --root DIR       Use an already-mounted target root (skips partition picker)
  --esp DEV        ESP device to mount under --root/boot/efi (with --root)
  --boot DEV       /boot device to mount under --root/boot (with --root)
  --home DEV       /home device to mount under --root/home (with --root)
  --mode MODE      auto | uefi | bios (overrides picker)
  --action ACTION  install (reinstall GRUB + rebuild menu) | menu (rebuild menu only)
  --disk DEV       Target disk for BIOS mode (default: derived from root partition)
  --ui BACKEND     auto | yad | zenity | cli
  --yes            Skip confirmation prompts
  --dry-run        Print the plan without mounting or writing
  -h, --help       Show this help

Runs from any Linux environment; elevates automatically via pkexec or sudo.
Refuses to modify the currently running system's own root / boot / ESP.
GUI needs: pacman -S yad  (or zenity).
EOF
}

# Preserve original arguments before the parse loop shifts them away, so
# automatic elevation can re-run this script with the same options.
ORIG_ARGS=("$@")
while [[ $# -gt 0 ]]; do
    case "$1" in
        --root)    ROOT="${2:-}"; shift 2 ;;
        --esp)     OPT_ESP="${2:-}"; shift 2 ;;
        --boot)    OPT_BOOT="${2:-}"; shift 2 ;;
        --home)    OPT_HOME="${2:-}"; shift 2 ;;
        --mode)    OPT_MODE="${2:-}"; shift 2 ;;
        --action)  OPT_ACTION="${2:-}"; shift 2 ;;
        --disk)    BOOT_DISK="${2:-}"; shift 2 ;;
        --ui)      UI_BACKEND="${2:-}"; shift 2 ;;
        --yes)     ASSUME_YES=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1 (try --help)" ;;
    esac
done

if [[ "$UI_BACKEND" == auto ]]; then
    if [[ -n "${DISPLAY:-}" ]] && command -v yad >/dev/null 2>&1; then
        UI_BACKEND="yad"
    elif [[ -n "${DISPLAY:-}" ]] && command -v zenity >/dev/null 2>&1; then
        UI_BACKEND="zenity"
    else
        UI_BACKEND="cli"
    fi
fi
[[ "$UI_BACKEND" == yad || "$UI_BACKEND" == zenity || "$UI_BACKEND" == cli ]] || \
    die "invalid --ui: $UI_BACKEND"

ui_dialog() {
    local kind="$1" text="$2"
    if [[ "$UI_BACKEND" == yad || "$UI_BACKEND" == zenity ]]; then
        "$UI_BACKEND" --"$kind" --title="通用启动修复器" --text="$text" 2>/dev/null || true
    else
        log "$text"
    fi
}
ui_info()    { ui_dialog info "$*"; }
ui_error()   { ui_dialog error "$*"; printf '[boot-repair] ERROR: %s\n' "$*" >&2; }
ui_confirm() {
    if (( ASSUME_YES )); then return 0; fi
    if [[ "$UI_BACKEND" == yad || "$UI_BACKEND" == zenity ]]; then
        "$UI_BACKEND" --question --title="通用启动修复器" --text="$1" 2>/dev/null
    else
        local ans
        read -r -p "$1 [y/N] " ans || true
        [[ "$ans" == y || "$ans" == Y || "$ans" == yes || "$ans" == YES ]]
    fi
}

# ---------- automatic elevation ----------
# Allow launching as a normal user from an installed system (not just Live ISO).
# --help has already exited above, so no password prompt for help.
if (( EUID != 0 )); then
    if [[ -n "${DISPLAY:-}" ]] && command -v pkexec >/dev/null 2>&1; then
        PK_ENV=(DISPLAY="${DISPLAY:-}")
        if [[ -n "${XAUTHORITY:-}" ]]; then PK_ENV+=("XAUTHORITY=$XAUTHORITY"); fi
        if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
            PK_ENV+=("DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS")
        fi
        exec pkexec env "${PK_ENV[@]}" "$0" "${ORIG_ARGS[@]}"
    elif command -v sudo >/dev/null 2>&1; then
        exec sudo "$0" "${ORIG_ARGS[@]}"
    elif command -v pkexec >/dev/null 2>&1; then
        exec pkexec "$0" "${ORIG_ARGS[@]}"
    else
        die "root privileges required; re-run with sudo or pkexec"
    fi
fi

# Refuse to repair the very system we are running on.
guard_running_system() {
    local dev cur_root cur_boot cur_esp
    [[ "$ROOT" != "/" ]] || die "禁止把当前运行系统的 / 作为修复目标"
    cur_root="$(findmnt -n -o SOURCE / 2>/dev/null || true)"
    cur_boot="$(findmnt -n -o SOURCE /boot 2>/dev/null || true)"
    cur_esp="$(findmnt -n -o SOURCE /boot/efi 2>/dev/null || true)"
    for dev in "$SEL_ROOT" "$SEL_ESP" "$SEL_BOOT"; do
        [[ -n "$dev" ]] || continue
        if [[ "$dev" == "$cur_root" || "$dev" == "$cur_boot" || "$dev" == "$cur_esp" ]]; then
            die "拒绝操作：$dev 是当前运行系统正在使用的分区。请只选择另一块硬盘上已挂载的目标系统分区。"
        fi
    done
}

# Set up chroot command: prefer arch-chroot, fall back to chroot + bind mounts
# so the tool also runs from non-Arch hosts.
CHROOT_BINDS=()
setup_chroot_env() {
    local root="$1"
    if command -v arch-chroot >/dev/null 2>&1; then
        CHROOT_CMD=(arch-chroot "$root")
        return 0
    fi
    command -v chroot >/dev/null || { echo "chroot missing" >&2; return 1; }
    mkdir -p "$root/dev" "$root/proc" "$root/sys" "$root/run"
    mount --bind /dev "$root/dev" || return 1
    CHROOT_BINDS+=("$root/dev")
    mount -t proc proc "$root/proc" || return 1
    CHROOT_BINDS+=("$root/proc")
    mount -t sysfs sys "$root/sys" || return 1
    CHROOT_BINDS+=("$root/sys")
    mount --bind /run "$root/run" || return 1
    CHROOT_BINDS+=("$root/run")
    CHROOT_CMD=(chroot "$root")
}
cleanup_chroot_env() {
    local i
    for ((i = ${#CHROOT_BINDS[@]} - 1; i >= 0; i--)); do
        umount "${CHROOT_BINDS[$i]}" 2>/dev/null || true
    done
    CHROOT_BINDS=()
}
cleanup_all() {
    cleanup_chroot_env
    umount_target
}

# ---------- preflight ----------
for tool in findmnt lsblk parted blkid; do
    command -v "$tool" >/dev/null || die "$tool missing (pacman -S util-linux parted)"
done
if ! command -v arch-chroot >/dev/null 2>&1 && ! command -v chroot >/dev/null 2>&1; then
    die "neither arch-chroot nor chroot found"
fi

if [[ -z "$ROOT" ]]; then
    # Interactive partition picker + mount management
    select_partitions || die "partition selection failed"
    guard_running_system
    if (( DRY_RUN )); then
        log "[dry-run] root=$SEL_ROOT esp=${SEL_ESP:-none} boot=${SEL_BOOT:-none} home=${SEL_HOME:-none}"
        log "[dry-run] mode=${OPT_MODE:-$SEL_MODE} action=${OPT_ACTION:-$SEL_ACTION} os-prober=$SEL_OSPROBER"
        exit 0
    fi
    ROOT="$DEFAULT_TARGET"
    mount_target "$ROOT" || die "failed to mount selected partitions"
    trap cleanup_all EXIT
else
    # Caller already mounted the target root; optionally mount extra partitions.
    [[ "$ROOT" != "/" ]] || die "禁止把当前运行系统的 / 作为修复目标"
    [[ -d "$ROOT" && -f "$ROOT/etc/fstab" && -d "$ROOT/boot" ]] || \
        die "$ROOT does not look like a mounted system (missing etc/fstab or boot)"
    SEL_ROOT="$(disk_of_path "$ROOT" 2>/dev/null || true)"
    guard_running_system
    if [[ -n "$OPT_BOOT" ]]; then
        mkdir -p "$ROOT/boot"
        mount "$OPT_BOOT" "$ROOT/boot" || die "cannot mount $OPT_BOOT on $ROOT/boot"
        MOUNTED_LIST+=("$ROOT/boot")
    fi
    if [[ -n "$OPT_ESP" ]]; then
        mkdir -p "$ROOT/boot/efi"
        mount "$OPT_ESP" "$ROOT/boot/efi" || die "cannot mount $OPT_ESP on $ROOT/boot/efi"
        MOUNTED_LIST+=("$ROOT/boot/efi")
    fi
    if [[ -n "$OPT_HOME" ]]; then
        mkdir -p "$ROOT/home"
        mount "$OPT_HOME" "$ROOT/home" || die "cannot mount $OPT_HOME on $ROOT/home"
        MOUNTED_LIST+=("$ROOT/home")
    fi
    trap cleanup_all EXIT
fi

if (( ! DRY_RUN )); then
    setup_chroot_env "$ROOT" || die "failed to set up chroot environment"
fi

MODE="${OPT_MODE:-$SEL_MODE}"
ACTION="${OPT_ACTION:-$SEL_ACTION}"
[[ "$MODE" == auto || "$MODE" == uefi || "$MODE" == bios ]] || die "invalid --mode: $MODE"
[[ "$ACTION" == install || "$ACTION" == menu ]] || die "invalid --action: $ACTION"
if [[ "$MODE" == auto ]]; then
    if [[ -d /sys/firmware/efi ]]; then MODE="uefi"; else MODE="bios"; fi
fi

log "target root: $ROOT"
log "mode: $MODE | action: $ACTION | os-prober: $SEL_OSPROBER"

if (( DRY_RUN )); then
    if [[ "$ACTION" == install ]]; then
        if [[ "$MODE" == uefi ]]; then
            log "[dry-run] chroot $ROOT: grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck"
        else
            log "[dry-run] chroot $ROOT: grub-install --target=i386-pc --recheck <DISK>"
        fi
    fi
    log "[dry-run] chroot $ROOT: grub-mkconfig -o /boot/grub/grub.cfg"
    exit 0
fi

if [[ "$ACTION" == install ]]; then
    if [[ "$MODE" == uefi ]]; then
        if ! esp="$(esp_chroot_dir "$ROOT")"; then
            die "no FAT32 ESP at $ROOT/boot/efi or $ROOT/boot; select a FAT32 EFI partition in the picker"
        fi
        log "ESP: ${ROOT}${esp} (in target: $esp)"
        ui_confirm "重装 UEFI GRUB 到 ${ROOT}${esp}？将覆盖 EFI/BOOT/BOOTX64.EFI。" || die "cancelled by user"
        install_grub_uefi "$ROOT"
    else
        if [[ -z "$BOOT_DISK" ]]; then
            BOOT_DISK="$(disk_of_path "$ROOT" 2>/dev/null || true)"
        fi
        [[ -n "$BOOT_DISK" && -b "$BOOT_DISK" ]] || \
            die "cannot determine BIOS target disk; pass --disk /dev/sdX"
        log "BIOS target disk: $BOOT_DISK"
        RUNNING_DISK="$(disk_of_path / 2>/dev/null || true)"
        if [[ -n "$RUNNING_DISK" && "$BOOT_DISK" == "$RUNNING_DISK" ]]; then
            ui_confirm "目标磁盘 $BOOT_DISK 与当前运行系统同盘，覆盖 MBR 可能影响当前系统启动。确定继续？" || die "cancelled by user"
        fi
        PTTYPE="$(blkid -p -s PTTYPE -o value "$BOOT_DISK" 2>/dev/null || true)"
        NEED_BIOS_GRUB=0
        if [[ "$PTTYPE" == "gpt" ]] && ! parted -s "$BOOT_DISK" print 2>/dev/null | grep -qi 'bios_grub'; then
            NEED_BIOS_GRUB=1
        fi
        ui_confirm "重装 BIOS GRUB 到 $BOOT_DISK？将覆盖 MBR / BIOS Boot Partition。" || die "cancelled by user"
        if (( NEED_BIOS_GRUB )); then
            ui_confirm "GPT 磁盘 $BOOT_DISK 缺少 bios_grub 分区，是否在首分区前空闲区创建？这会修改分区表。" || die "cancelled by user"
            ensure_bios_grub "$BOOT_DISK"
        fi
        install_grub_bios "$ROOT" "$BOOT_DISK"
    fi
fi

# Always regenerate grub.cfg (both "install" and "menu" actions).
rebuild_grub_menu "$ROOT" "$SEL_OSPROBER" || die "grub-mkconfig failed"
if [[ "$ACTION" == menu ]]; then
    ui_info "已重建 /boot/grub/grub.cfg，菜单已更新（未覆盖 EFI 引导文件）。请重启验证。"
else
    ui_info "GRUB 引导器与启动菜单已修复完成，可以重启验证。"
fi
log "done"
