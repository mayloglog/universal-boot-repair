#!/bin/bash
# Shared target distro detection and platform-adapter dispatch.
#
# UBR_TARGET_FAMILY = arch   (Arch / Manjaro / derivative)
#                   = debian (Ubuntu / Debian / Linux Mint / Pop!_OS / ...)
#                   = fedora (Fedora / RHEL / CentOS / Rocky / AlmaLinux)
# Detected from <target>/etc/os-release so the tool works across families
# regardless of which distro the host/Live ISO is running.
#
# Platform-specific code lives in arch/arch-distro.sh, debian/debian-distro.sh
# and fedora/fedora-distro.sh. All are loaded from $UBR_PLATFORM_DIR (the source
# checkout root or /usr/share/boot-repair when installed) by
# ubr_load_platform_adapter(); every ubr_target_* function below dispatches to
# the matching adapter implementation.

UBR_TARGET_FAMILY="arch"
UBR_TARGET_ID=""
UBR_TARGET_NAME=""
UBR_TARGET_ADAPTER=""

ubr_detect_target_distro() {
    local root="$1" id="" like="" pretty=""
    if [[ -f "$root/etc/os-release" ]]; then
        # shellcheck disable=SC1090
        . "$root/etc/os-release"
    fi
    UBR_TARGET_ID="${ID:-unknown}"
    UBR_TARGET_NAME="${PRETTY_NAME:-${NAME:-Linux}}"
    like="${ID_LIKE:-}"
    case " ${UBR_TARGET_ID} ${like} " in
        *ubuntu*|*debian*|*linuxmint*|*pop*|*elementary*|*zorin*|*kali*|*raspbian*|*mxlinux*|*deepin*|*neon*)
            UBR_TARGET_FAMILY="debian" ;;
        *fedora*|*rhel*|*centos*|*rocky*|*almalinux*|*ol*)
            UBR_TARGET_FAMILY="fedora" ;;
        *)
            UBR_TARGET_FAMILY="arch" ;;
    esac
    export UBR_TARGET_FAMILY UBR_TARGET_ID UBR_TARGET_NAME
}

# Load <arch|debian|fedora>/<family>-distro.sh from the checkout root or
# installed data directory. Called once after ubr_detect_target_distro().
ubr_load_platform_adapter() {
    local family="${1:-$UBR_TARGET_FAMILY}" rel="" dir="${UBR_PLATFORM_DIR:-}"
    case "$family" in
        debian) rel="debian/debian-distro.sh" ;;
        fedora) rel="fedora/fedora-distro.sh" ;;
        arch)   rel="arch/arch-distro.sh" ;;
        *)      printf '[boot-repair] ERROR: unsupported target family: %s\n' "$family" >&2
                return 1 ;;
    esac
    if [[ -z "$dir" || ! -f "$dir/$rel" ]]; then
        printf '[boot-repair] ERROR: platform adapter not found (%s/%s)\n' "${dir:-<unset>}" "$rel" >&2
        return 1
    fi
    # shellcheck source=/dev/null
    source "$dir/$rel"
    UBR_TARGET_ADAPTER="$dir/$rel"
    export UBR_TARGET_ADAPTER
}

# ---- dispatch to the active platform adapter ----
ubr_target_call() {
    local fn="$1"; shift
    case "$UBR_TARGET_FAMILY" in
        debian) "ubr_debian_${fn}" "$@" ;;
        fedora) "ubr_fedora_${fn}" "$@" ;;
        arch)   "ubr_arch_${fn}" "$@" ;;
        *)      printf '[boot-repair] ERROR: unsupported target family: %s\n' "$UBR_TARGET_FAMILY" >&2
                return 1 ;;
    esac
}

ubr_target_grub_hint()        { ubr_target_call grub_hint "$@"; }
ubr_target_prober_hint()      { ubr_target_call prober_hint "$@"; }
ubr_target_grub_install_cmd() { ubr_target_call grub_install_cmd "$@"; }
ubr_target_grub_cfg_path()    { ubr_target_call grub_cfg_path "$@"; }
ubr_target_find_kernel()      { ubr_target_call find_kernel "$@"; }
ubr_target_find_initrd()      { ubr_target_call find_initrd "$@"; }
ubr_target_menu_cmd()         { ubr_target_call menu_cmd "$@"; }
ubr_target_secure_boot_script()  { ubr_target_call secure_boot_script "$@"; }
ubr_target_uefi_install_script() { ubr_target_call uefi_install_script "$@"; }

# Locate the *host* GRUB menu (may be Fedora /boot/grub2/grub.cfg while the
# target is Arch/Debian, or vice versa). Prefer the file that actually exists.
ubr_host_grub_cfg() {
    local cand
    for cand in /boot/grub2/grub.cfg /boot/grub/grub.cfg; do
        [[ -f "$cand" ]] && { printf '%s\n' "$cand"; return 0; }
    done
    printf '/boot/grub/grub.cfg\n'
}

# True when the host booted with UEFI Secure Boot enabled.
ubr_secure_boot_enabled() {
    local efivar="/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    if [[ -f "$efivar" ]]; then
        local byte
        byte="$(od -An -tu1 -j4 -N1 "$efivar" 2>/dev/null | tr -d '[:space:]')"
        [[ "$byte" == "1" ]] && return 0
        return 1
    fi
    if command -v mokutil >/dev/null 2>&1; then
        mokutil --sb-state 2>/dev/null | grep -qi 'enabled' && return 0
    fi
    return 1
}
