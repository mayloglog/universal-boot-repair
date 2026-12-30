#!/bin/bash
# Debian / Ubuntu specific adaptations for universal-boot-repair.
#
# Loaded by lib/distro.sh (ubr_load_platform_adapter) after the target
# distribution family has been detected. All functions here are also used
# when a Debian/Ubuntu host repairs an Arch/Manjaro target, so keep the two
# adapter files installed together in every package.

ubr_debian_grub_hint() {
    printf 'apt install grub-common grub2-common grub-efi-amd64-bin grub-pc-bin'
}

ubr_debian_prober_hint() {
    printf 'apt install os-prober'
}

ubr_debian_grub_install_cmd() {
    printf 'grub-install'
}

ubr_debian_grub_cfg_path() {
    printf '/boot/grub/grub.cfg'
}

# Empty: use the generic grub-install UEFI path in lib/grub-common.sh.
ubr_debian_uefi_install_script() {
    :
}

# Print the kernel filename inside <root>/boot, or return 1.
# Skip signed/backup duplicates; newest version first.
ubr_debian_find_kernel() {
    local root="$1" cand
    while IFS= read -r cand; do
        if [[ -f "$root/boot/$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done < <(find "$root/boot" -maxdepth 1 -type f -name 'vmlinuz-*' \
                ! -name '*.efi.signed' ! -name '*.old' -printf '%f\n' 2>/dev/null | sort -V -r)
    return 1
}

# Print the initramfs filename matching $kernel inside <root>/boot, or return 1.
ubr_debian_find_initrd() {
    local root="$1" kernel="$2" base="${2#vmlinuz-}" cand
    for cand in "initrd.img-${base}" "initrd.img"; do
        if [[ -f "$root/boot/$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    return 1
}

# Shell command executed inside chroot to regenerate /boot/grub/grub.cfg.
# update-grub (grub2-common) honours /etc/default/grub.d snippets.
ubr_debian_menu_cmd() {
    printf 'if command -v update-grub >/dev/null 2>&1; then update-grub; else grub-mkconfig -o /boot/grub/grub.cfg; fi'
}

# Shell snippet executed inside chroot after UEFI grub-install when Secure Boot
# is enabled: prefer an already-signed shim from the ESP over an unsigned
# BOOTX64.EFI that the firmware would reject. Expects $1 = ESP path in chroot.
ubr_debian_secure_boot_script() {
    cat <<'SH'
esp="$1"
shim=""
for p in "$esp/EFI/ubuntu/shimx64.efi" "$esp/EFI/debian/shimx64.efi" \
         "$esp/EFI/BOOT/shimx64.efi" "/usr/share/shim-signed/shimx64.efi"; do
    if [[ -f "$p" ]]; then shim="$p"; break; fi
done
if [[ -n "$shim" ]]; then
    cp -f "$shim" "$esp/EFI/BOOT/BOOTX64.EFI"
    if [[ -f /usr/share/grub/x86_64-efi-signed/grubx64.efi.signed ]]; then
        cp -f /usr/share/grub/x86_64-efi-signed/grubx64.efi.signed "$esp/EFI/BOOT/grubx64.efi"
    fi
    echo "Secure Boot: installed signed shim to $esp/EFI/BOOT/BOOTX64.EFI" >&2
else
    echo "WARNING: Secure Boot is enabled and no signed shim was found; BOOTX64.EFI may be rejected by firmware" >&2
fi
SH
}
