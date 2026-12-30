#!/bin/bash
# Arch / Manjaro specific adaptations for universal-boot-repair.
#
# Loaded by lib/distro.sh (ubr_load_platform_adapter) after the target
# distribution family has been detected. All functions here are also used
# when an Arch host repairs a Debian/Ubuntu target, so keep the two adapter
# files installed together in every package.

ubr_arch_grub_hint() {
    printf 'pacman -S grub'
}

ubr_arch_prober_hint() {
    printf 'pacman -S os-prober'
}

ubr_arch_grub_install_cmd() {
    printf 'grub-install'
}

ubr_arch_grub_cfg_path() {
    printf '/boot/grub/grub.cfg'
}

# Empty: use the generic grub-install UEFI path in lib/grub-common.sh.
ubr_arch_uefi_install_script() {
    :
}

# Print the kernel filename inside <root>/boot, or return 1.
ubr_arch_find_kernel() {
    local root="$1" cand
    for cand in vmlinuz-linux vmlinuz-linux-lts vmlinuz-linux-zen vmlinuz-linux-hardened; do
        if [[ -f "$root/boot/$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    while IFS= read -r cand; do
        if [[ -f "$root/boot/$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done < <(find "$root/boot" -maxdepth 1 -type f -name 'vmlinuz-*' \
                ! -name '*-generic' ! -name '*.efi.signed' ! -name '*.old' \
                -printf '%f\n' 2>/dev/null | sort -V -r)
    return 1
}

# Print the initramfs filename matching $kernel inside <root>/boot, or return 1.
ubr_arch_find_initrd() {
    local root="$1" kernel="$2" base="${2#vmlinuz-}" cand
    for cand in "initramfs-${base}.img" "initramfs-linux.img"; do
        if [[ -f "$root/boot/$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    return 1
}

# Shell command executed inside chroot to regenerate /boot/grub/grub.cfg.
ubr_arch_menu_cmd() {
    printf 'grub-mkconfig -o /boot/grub/grub.cfg'
}

# Shell snippet executed inside chroot after UEFI grub-install when Secure Boot
# is enabled. Arch/Manjaro do not ship a signed shim by default: no-op.
ubr_arch_secure_boot_script() {
    printf ':\n'
}
