#!/bin/bash
# Fedora / RHEL / CentOS / Rocky / AlmaLinux specific adaptations for
# universal-boot-repair.
#
# Loaded by lib/distro.sh (ubr_load_platform_adapter) after the target
# distribution family has been detected. All adapter files are installed
# together in every package so any host can repair any supported target.

ubr_fedora_grub_hint() {
    printf 'dnf install grub2-tools shim-x64 grub2-efi-x64 grub2-pc'
}

ubr_fedora_prober_hint() {
    printf 'dnf install os-prober'
}

# GRUB command names on Fedora/RHEL are grub2-install / grub2-mkconfig.
ubr_fedora_grub_install_cmd() {
    printf 'grub2-install'
}

# GRUB menu location on Fedora 34+ (and RHEL 9+).
ubr_fedora_grub_cfg_path() {
    printf '/boot/grub2/grub.cfg'
}

# Print the kernel filename inside <root>/boot, or return 1.
# Fedora names kernels vmlinuz-<ver>.x86_64 (with .fcNN in <ver>).
ubr_fedora_find_kernel() {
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
# Fedora uses initramfs-<ver>.x86_64.img (dracut), not initrd.img-<ver>.
ubr_fedora_find_initrd() {
    local root="$1" kernel="$2" base="${2#vmlinuz-}" cand
    for cand in "initramfs-${base}.img" "initramfs-${base}" "initrd.img-${base}"; do
        if [[ -f "$root/boot/$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    return 1
}

# Shell command executed inside chroot to regenerate /boot/grub2/grub.cfg.
# Fedora 34+ reads /boot/grub2/grub.cfg via the ESP stub; Fedora's grub2-tools
# also pulls in BLS entries from /boot/loader/entries.
ubr_fedora_menu_cmd() {
    printf 'if command -v grub2-mkconfig >/dev/null 2>&1; then grub2-mkconfig -o /boot/grub2/grub.cfg; else grub-mkconfig -o /boot/grub/grub.cfg; fi'
}

# UEFI installation snippet executed inside chroot: $1 = ESP path, $2 = sb,
# $3 = hint. Fedora 34+ ships signed shim + grubx64.efi in the ESP and does
# NOT recommend grub2-install on UEFI systems (it would overwrite the signed
# binaries). Prefer copying the existing signed shim/grubx64.efi to the
# removable EFI/BOOT path, and only fall back to grub2-install if missing.
ubr_fedora_uefi_install_script() {
    cat <<'SH'
esp="$1" sb="$2" hint="$3"
mkdir -p "$esp/EFI/BOOT" "$esp/EFI/fedora"
shim=""
for p in "$esp/EFI/fedora/shimx64.efi" "$esp/EFI/BOOT/shimx64.efi" "$esp/EFI/BOOT/BOOTX64.EFI"; do
    if [[ -f "$p" ]]; then shim="$p"; break; fi
done
grub_efi=""
for p in "$esp/EFI/fedora/grubx64.efi" "$esp/EFI/BOOT/grubx64.efi"; do
    if [[ -f "$p" ]]; then grub_efi="$p"; break; fi
done
if [[ -n "$shim" && -n "$grub_efi" ]]; then
    [[ "$shim" == "$esp/EFI/BOOT/BOOTX64.EFI" ]] || cp -f "$shim" "$esp/EFI/BOOT/BOOTX64.EFI"
    [[ "$grub_efi" == "$esp/EFI/BOOT/grubx64.efi" ]] || cp -f "$grub_efi" "$esp/EFI/BOOT/grubx64.efi"
    if [[ -f "$esp/EFI/fedora/mmx64.efi" ]]; then
        cp -f "$esp/EFI/fedora/mmx64.efi" "$esp/EFI/BOOT/mmx64.efi"
    fi
    # Fedora 34+ ESP stub forwards to /boot/grub2/grub.cfg; recreate only if
    # missing, using the /boot (or /) filesystem UUID.
    if [[ ! -f "$esp/EFI/fedora/grub.cfg" ]]; then
        bootdev="$(findmnt -n -o SOURCE /boot 2>/dev/null || findmnt -n -o SOURCE / 2>/dev/null || true)"
        uuid="$(blkid -s UUID -o value "$bootdev" 2>/dev/null || true)"
        if [[ -n "$uuid" ]]; then
            printf 'search --no-floppy --fs-uuid --set=dev %s\nset prefix=($dev)/boot/grub2\nexport $prefix\nconfigfile $prefix/grub.cfg\n' \
                "$uuid" > "$esp/EFI/fedora/grub.cfg"
        fi
    fi
    echo "Fedora: installed signed shim/grubx64.efi to $esp/EFI/BOOT" >&2
elif command -v grub2-install >/dev/null 2>&1; then
    grub2-install --target=x86_64-efi --efi-directory="$esp" --removable --recheck
    if [[ "$sb" == "1" ]]; then
        echo "WARNING: Secure Boot enabled and no signed Fedora shim found; BOOTX64.EFI may be rejected" >&2
    fi
else
    echo "grub2-install missing in target; $hint" >&2
    exit 1
fi
SH
}

# Secure Boot handling is already covered by ubr_fedora_uefi_install_script().
ubr_fedora_secure_boot_script() {
    printf ':\n'
}
