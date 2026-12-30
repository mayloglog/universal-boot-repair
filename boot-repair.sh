#!/bin/bash
# universal-boot-repair
#
# Reinstall GRUB, rebuild the GRUB menu, or append a single boot entry for an
# already-installed Arch/Manjaro or Ubuntu/Debian-family system on another disk.
# Runs from ANY Linux environment (Live ISO or an installed system):
# automatically elevates via pkexec/sudo, lets the user pick EFI, root, /boot
# and /home partitions in a localized GUI (yad or zenity fallback) or on the
# terminal, mounts them under a temporary root, and unmounts everything on exit.
#
# Refuses to touch partitions that the currently running system is using.
# Does NOT touch mkinitcpio, users, sudoers, network or the package set.
# GRUB_DISABLE_OS_PROBER is enabled only for one GRUB menu rebuild and restored.
#
# Not supported yet: LUKS unlock, Btrfs subvolume discovery, LVM, soft RAID,
# systemd-boot and Windows BCD repair.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Works both from a source checkout (./lib, ./arch, ./debian) and from the
# installed package (/usr/share/boot-repair/{lib,arch,debian}).
# UBR_LIB_DIR / UBR_PLATFORM_DIR let a self-contained AppImage use its bundled
# scripts even after pkexec/sudo elevation resets most environment variables.
LIB_DIR="${UBR_LIB_DIR:-$SCRIPT_DIR/lib}"
if [[ ! -d "$LIB_DIR" ]]; then
    LIB_DIR="/usr/share/boot-repair/lib"
fi
if [[ ! -d "$LIB_DIR" ]]; then
    printf '[boot-repair] ERROR: library directory not found (tried %s and /usr/share/boot-repair/lib)\n' "$SCRIPT_DIR/lib" >&2
    exit 1
fi
export LIB_DIR
if [[ -z "${UBR_PLATFORM_DIR:-}" ]]; then
    if [[ -d "$SCRIPT_DIR/arch" && -d "$SCRIPT_DIR/debian" ]]; then
        UBR_PLATFORM_DIR="$SCRIPT_DIR"
    elif [[ -d /usr/share/boot-repair/arch && -d /usr/share/boot-repair/debian ]]; then
        UBR_PLATFORM_DIR="/usr/share/boot-repair"
    else
        UBR_PLATFORM_DIR=""
    fi
fi
export UBR_PLATFORM_DIR

# Preserve original arguments before the parse loop shifts them away, so
# automatic elevation can re-run this script with the same options.
ORIG_ARGS=("$@")
# --lang must be honoured before loading the message catalog.
for ((_i = 0; _i < ${#ORIG_ARGS[@]}; _i++)); do
    if [[ "${ORIG_ARGS[$_i]}" == "--lang" && -n "${ORIG_ARGS[$((_i + 1))]:-}" ]]; then
        export BOOT_REPAIR_LANG="${ORIG_ARGS[$((_i + 1))]}"
    fi
done

# shellcheck source=lib/i18n.sh
source "$LIB_DIR/i18n.sh"
# shellcheck source=lib/distro.sh
source "$LIB_DIR/distro.sh"
# shellcheck source=lib/grub-common.sh
source "$LIB_DIR/grub-common.sh"
# shellcheck source=lib/partition-ui.sh
source "$LIB_DIR/partition-ui.sh"

DEFAULT_TARGET="/mnt/boot-repair-target"
ROOT=""
OPT_MODE=""
OPT_ACTION=""
OPT_CFG=""
BOOT_DISK=""
OPT_ESP=""
OPT_BOOT=""
OPT_HOME=""
ASSUME_YES=0
ALLOW_RUNNING=0
DRY_RUN=0
UI_BACKEND="auto"

log()   { printf '[boot-repair] %s\n' "$*"; }
die()   { printf '[boot-repair] ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
    cat <<EOF
$(trf usage_header "$(basename "$0")")

$(tr usage_desc)
$(tr usage_options)

$(tr usage_footer)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --root)    ROOT="${2:-}"; shift 2 ;;
        --esp)     OPT_ESP="${2:-}"; shift 2 ;;
        --boot)    OPT_BOOT="${2:-}"; shift 2 ;;
        --home)    OPT_HOME="${2:-}"; shift 2 ;;
        --mode)    OPT_MODE="${2:-}"; shift 2 ;;
        --action)  OPT_ACTION="${2:-}"; shift 2 ;;
        --grub-cfg) OPT_CFG="${2:-}"; shift 2 ;;
        --disk)    BOOT_DISK="${2:-}"; shift 2 ;;
        --ui)      UI_BACKEND="${2:-}"; shift 2 ;;
        --lang)    shift 2 ;;
        --yes)     ASSUME_YES=1; shift ;;
        --allow-running) ALLOW_RUNNING=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "$(tr err_unknown_opt): $1" ;;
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
    die "$(tr err_invalid_ui): $UI_BACKEND"

ui_dialog() {
    local kind="$1" text="$2"
    if [[ "$UI_BACKEND" == yad || "$UI_BACKEND" == zenity ]]; then
        "$UI_BACKEND" --"$kind" --title="$(tr app_name)" --text="$text" 2>/dev/null || true
    else
        log "$text"
    fi
}
ui_info()    { ui_dialog info "$*"; }
ui_error()   { ui_dialog error "$*"; printf '[boot-repair] ERROR: %s\n' "$*" >&2; }
ui_confirm() {
    if (( ASSUME_YES )); then return 0; fi
    if [[ "$UI_BACKEND" == yad || "$UI_BACKEND" == zenity ]]; then
        "$UI_BACKEND" --question --title="$(tr app_name)" --text="$1" 2>/dev/null
    else
        local ans
        read -r -p "$1 [y/N] " ans || true
        [[ "$ans" == y || "$ans" == Y || "$ans" == yes || "$ans" == YES ]]
    fi
}

# ---------- automatic elevation ----------
# Allow launching as a normal user from an installed system (not just Live ISO).
# --help has already exited above, so no password prompt for help.
# Preserve the detected UI language and display env vars across sudo/pkexec.
if (( EUID != 0 )); then
    ELEV_ENV=(env "BOOT_REPAIR_LANG=$UBR_LANG")
    [[ -n "${UBR_LIB_DIR:-}" ]] && ELEV_ENV+=("UBR_LIB_DIR=$UBR_LIB_DIR")
    [[ -n "${UBR_PLATFORM_DIR:-}" ]] && ELEV_ENV+=("UBR_PLATFORM_DIR=$UBR_PLATFORM_DIR")
    [[ -n "${DISPLAY:-}" ]] && ELEV_ENV+=("DISPLAY=$DISPLAY")
    # pkexec resets HOME to /root, so an empty XAUTHORITY makes root look for
    # /root/.Xauthority and GTK fails with "Authorization required, but no
    # authorization protocol specified". Pass the user's Xauthority explicitly.
    ELEV_XAUTH="${XAUTHORITY:-}"
    if [[ -z "$ELEV_XAUTH" && -n "${HOME:-}" && -f "$HOME/.Xauthority" ]]; then
        ELEV_XAUTH="$HOME/.Xauthority"
    fi
    [[ -n "$ELEV_XAUTH" ]] && ELEV_ENV+=("XAUTHORITY=$ELEV_XAUTH")
    [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] && ELEV_ENV+=("DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS")
    # Some X sessions (e.g. Fedora/Cinnamon) authorize local users via
    # xhost SI:localuser:<user> instead of an Xauthority cookie file. After
    # pkexec/sudo the caller becomes root, which is not on that list, so GTK
    # fails with "Authorization required, but no authorization protocol
    # specified". Grant local root X access before elevating when needed.
    if [[ -n "${DISPLAY:-}" ]] && command -v xhost >/dev/null 2>&1; then
        if ! xhost 2>/dev/null | grep -q 'SI:localuser:root'; then
            xhost +SI:localuser:root >/dev/null 2>&1 || true
        fi
    fi
    if [[ -n "${DISPLAY:-}" ]] && command -v pkexec >/dev/null 2>&1; then
        exec pkexec "${ELEV_ENV[@]}" "$0" "${ORIG_ARGS[@]}"
    elif command -v sudo >/dev/null 2>&1; then
        exec sudo "${ELEV_ENV[@]}" "$0" "${ORIG_ARGS[@]}"
    elif command -v pkexec >/dev/null 2>&1; then
        exec pkexec "${ELEV_ENV[@]}" "$0" "${ORIG_ARGS[@]}"
    else
        die "$(tr err_root_priv_required)"
    fi
fi

# Warn / confirm before repairing the very system we are running on.
# The user can target the local EFI/GRUB explicitly; --allow-running skips the
# extra confirmation (--yes also skips it), and --dry-run never prompts.
guard_running_system() {
    local dev hit="" cur_root cur_boot cur_esp
    local running=0
    cur_root="$(findmnt -n -o SOURCE / 2>/dev/null || true)"
    cur_boot="$(findmnt -n -o SOURCE /boot 2>/dev/null || true)"
    cur_esp="$(findmnt -n -o SOURCE /boot/efi 2>/dev/null || true)"
    [[ "$ROOT" == "/" ]] && running=1
    for dev in "$SEL_ROOT" "$SEL_ESP" "$SEL_BOOT"; do
        [[ -n "$dev" ]] || continue
        if [[ "$dev" == "$cur_root" || "$dev" == "$cur_boot" || "$dev" == "$cur_esp" ]]; then
            running=1
            hit="$dev"
            break
        fi
    done
    (( running )) || return 0
    if (( ALLOW_RUNNING )); then
        log "$(tr warn_running)"
        return 0
    fi
    (( DRY_RUN )) && { log "$(tr warn_running)"; return 0; }
    ui_confirm "$(tr confirm_running)" || {
        trf err_running_dev "${hit:-/}" >&2
        exit 1
    }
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
    command -v chroot >/dev/null || { echo "$(tr err_no_chroot)" >&2; return 1; }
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
    command -v "$tool" >/dev/null || die "$tool $(tr err_tool_missing)"
done

if [[ -z "$ROOT" ]]; then
    # Interactive partition picker + mount management
    select_partitions || die "$(tr err_selection_failed)"
    cur_root_dev="$(findmnt -n -o SOURCE / 2>/dev/null || true)"
    if [[ -n "$cur_root_dev" && -n "$SEL_ROOT" && "$SEL_ROOT" == "$cur_root_dev" ]]; then
        # The user chose the running system: repair it in place, no mount/chroot.
        ROOT="/"
    fi
    guard_running_system
    if (( DRY_RUN )); then
        log "[dry-run] root=${ROOT}/${SEL_ROOT} esp=${SEL_ESP:-none} boot=${SEL_BOOT:-none} home=${SEL_HOME:-none}"
        log "[dry-run] mode=${OPT_MODE:-$SEL_MODE} action=${OPT_ACTION:-$SEL_ACTION} os-prober=$SEL_OSPROBER"
        exit 0
    fi
    if [[ "$ROOT" != "/" ]]; then
        ROOT="$DEFAULT_TARGET"
        mount_target "$ROOT" || die "$(tr err_mount_failed)"
    fi
    trap cleanup_all EXIT
else
    # Caller already mounted the target root; optionally mount extra partitions.
    if [[ "$ROOT" != "/" ]]; then
        [[ -d "$ROOT" && -f "$ROOT/etc/fstab" && -d "$ROOT/boot" ]] || \
            die "$ROOT does not look like a mounted system (missing etc/fstab or boot)"
    fi
    SEL_ROOT="$(device_of_path "$ROOT" 2>/dev/null || true)"
    guard_running_system
    if [[ "$ROOT" != "/" ]]; then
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
    fi
    trap cleanup_all EXIT
fi

ubr_detect_target_distro "$ROOT"
ubr_load_platform_adapter "$UBR_TARGET_FAMILY" || die "$(tr err_no_platform)"
MODE="${OPT_MODE:-$SEL_MODE}"
ACTION="${OPT_ACTION:-$SEL_ACTION}"
[[ "$MODE" == auto || "$MODE" == uefi || "$MODE" == bios ]] || die "$(tr err_invalid_mode): $MODE"
[[ "$ACTION" == install || "$ACTION" == menu || "$ACTION" == add ]] || die "$(tr err_invalid_action): $ACTION"
if [[ "$MODE" == auto ]]; then
    if [[ -d /sys/firmware/efi ]]; then MODE="uefi"; else MODE="bios"; fi
fi

log "$(tr log_target_root): $ROOT"
log "$(trf log_target_distro "$UBR_TARGET_NAME" "$UBR_TARGET_FAMILY")"
log "$(tr log_mode): $MODE | action: $ACTION | os-prober: $SEL_OSPROBER"

# ---------- action: add boot entry only ----------
# Keeps GRUB and every existing menu line intact: only appends a menuentry.
if [[ "$ACTION" == add ]]; then
    case "${OPT_CFG:-$SEL_CFG}" in
        host|"")   GRUB_CFG="$(ubr_host_grub_cfg)" ;;
        target)    GRUB_CFG="${ROOT%/}$(ubr_target_grub_cfg_path)" ;;
        /*)        GRUB_CFG="${OPT_CFG:-$SEL_CFG}" ;;
        *)         die "$(tr err_invalid_cfg): $OPT_CFG" ;;
    esac
    log "$(tr log_cfg_file): $GRUB_CFG"
    if (( DRY_RUN )); then
        log "$(tr log_dry_add) $GRUB_CFG"
        exit 0
    fi
    [[ -f "$GRUB_CFG" ]] || die "$(tr err_no_grub_cfg): $GRUB_CFG"
    root_dev="$(device_of_path "$ROOT" 2>/dev/null || true)"
    [[ -n "$root_dev" ]] || die "$(tr err_dev_not_found): $ROOT"
    boot_dev="$(device_of_path "$ROOT/boot" 2>/dev/null || true)"
    [[ "$boot_dev" != "$root_dev" ]] || boot_dev=""
    ui_confirm "$(trf confirm_add "$root_dev" "$GRUB_CFG")" || die "$(tr err_cancelled)"
    set +e
    backup="$(append_boot_entry "$ROOT" "$GRUB_CFG" "$root_dev" "$boot_dev")"
    rc=$?
    set -e
    if (( rc == 2 )); then
        die "$(trf err_entry_exists "$GRUB_CFG")"
    elif (( rc != 0 )); then
        die "$(tr err_no_kernel)"
    fi
    log "$(trf log_added_entry "$GRUB_CFG" "$backup")"
    ui_info "$(tr info_add_done)"
    log "$(tr log_done)"
    exit 0
fi

# ---------- actions: install / menu ----------
if (( ! DRY_RUN )) && [[ "$ROOT" != "/" ]]; then
    setup_chroot_env "$ROOT" || die "failed to set up chroot environment"
fi

if (( DRY_RUN )); then
    if [[ "$ACTION" == install ]]; then
        grbinst="$(ubr_target_grub_install_cmd)"
        if [[ "$MODE" == uefi ]]; then
            if [[ -n "$(ubr_target_uefi_install_script)" ]]; then
                log "[dry-run] chroot: $(ubr_target_grub_install_cmd) UEFI signed shim install (ESP -> EFI/BOOT)"
            else
                log "$(tr log_dry_install_uefi | sed "s/grub-install/$grbinst/")"
            fi
        else
            log "$(tr log_dry_install_bios | sed "s/grub-install/$grbinst/")"
        fi
    fi
    log "$(tr log_dry_menu): $(ubr_target_menu_cmd)"
    exit 0
fi

if [[ "$ACTION" == install ]]; then
    if [[ "$MODE" == uefi ]]; then
        if ! esp="$(esp_chroot_dir "$ROOT")"; then
            die "$(tr err_no_esp)"
        fi
        log "$(tr log_esp): ${ROOT}${esp} (in target: $esp)"
        SB=0
        if ubr_secure_boot_enabled; then
            SB=1
            if [[ "$UBR_TARGET_FAMILY" == "debian" || "$UBR_TARGET_FAMILY" == "fedora" ]]; then
                ui_info "$(tr warn_secure_boot)"
            fi
        fi
        ui_confirm "$(trf confirm_uefi "${ROOT}${esp}")" || die "$(tr err_cancelled)"
        install_grub_uefi "$ROOT" "$SB"
    else
        if [[ -z "$BOOT_DISK" ]]; then
            BOOT_DISK="$(disk_of_path "$ROOT" 2>/dev/null || true)"
        fi
        [[ -n "$BOOT_DISK" && -b "$BOOT_DISK" ]] || die "$(tr err_no_disk)"
        log "$(tr log_bios_disk): $BOOT_DISK"
        RUNNING_DISK="$(disk_of_path / 2>/dev/null || true)"
        if [[ -n "$RUNNING_DISK" && "$BOOT_DISK" == "$RUNNING_DISK" ]]; then
            ui_confirm "$(trf confirm_same_disk "$BOOT_DISK")" || die "$(tr err_cancelled)"
        fi
        PTTYPE="$(blkid -p -s PTTYPE -o value "$BOOT_DISK" 2>/dev/null || true)"
        NEED_BIOS_GRUB=0
        if [[ "$PTTYPE" == "gpt" ]] && ! parted -s "$BOOT_DISK" print 2>/dev/null | grep -qi 'bios_grub'; then
            NEED_BIOS_GRUB=1
        fi
        ui_confirm "$(trf confirm_bios "$BOOT_DISK")" || die "$(tr err_cancelled)"
        if (( NEED_BIOS_GRUB )); then
            ui_confirm "$(trf confirm_bios_grub "$BOOT_DISK")" || die "$(tr err_cancelled)"
            ensure_bios_grub "$BOOT_DISK"
        fi
        install_grub_bios "$ROOT" "$BOOT_DISK"
    fi
fi

rebuild_grub_menu "$ROOT" "$SEL_OSPROBER" || die "$(tr err_grub_mkconfig)"
if [[ "$ACTION" == menu ]]; then
    ui_info "$(tr info_menu_done)"
else
    ui_info "$(tr info_install_done)"
fi
log "$(tr log_done)"
