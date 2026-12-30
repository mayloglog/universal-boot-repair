#!/bin/bash
# Target distro detection and GRUB/tooling adaptation for universal-boot-repair.
#
# UBR_TARGET_FAMILY = arch   (Arch / Manjaro / derivative)
#                   = debian (Ubuntu / Debian / Linux Mint / Pop!_OS / ...)
# Detected from <target>/etc/os-release so the tool works on either family
# regardless of which distro the host/Live ISO is running.

UBR_TARGET_FAMILY="arch"
UBR_TARGET_ID=""
UBR_TARGET_NAME=""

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
        *)
            UBR_TARGET_FAMILY="arch" ;;
    esac
    export UBR_TARGET_FAMILY UBR_TARGET_ID UBR_TARGET_NAME
}

# Distro-specific hint printed when GRUB tools are missing inside the target.
ubr_target_grub_hint() {
    case "$UBR_TARGET_FAMILY" in
        debian) printf 'apt install grub-common grub2-common grub-efi-amd64-bin grub-pc-bin' ;;
        *)      printf 'pacman -S grub' ;;
    esac
}

# Distro-specific hint printed when os-prober is missing inside the target.
ubr_target_prober_hint() {
    case "$UBR_TARGET_FAMILY" in
        debian) printf 'apt install os-prober' ;;
        *)      printf 'pacman -S os-prober' ;;
    esac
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
