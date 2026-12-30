#!/bin/bash
# Shared GRUB detection and installation helpers.
# Adapted from arch-mini/calamares/scripts/calamares-final (the logic that has
# already been tested during arch-mini / manjaro-mini installations).
#
# Conventions:
#   ROOT  = mount point of the installed system's "/" as seen from the Live ISO
#   Everything else in this file prints absolute paths *inside* the target
#   system (e.g. /boot/efi), because those are the paths used inside chroot.
#
# CHROOT_CMD is set by setup_chroot_env() in boot-repair.sh to either
# (arch-chroot "$root") or (chroot "$root") with manual bind mounts.
CHROOT_CMD=()

# Find the mounted FAT32 EFI System Partition inside $ROOT.
# Users frequently mount the ESP at /boot/efi (standard) or directly at /boot.
# Detect by filesystem type instead of assuming one mount point.
esp_chroot_dir() {
    local root="$1" cand ft
    for cand in /boot/efi /boot; do
        ft="$(findmnt -n -o FSTYPE "${root}${cand}" 2>/dev/null || true)"
        case "$ft" in
            vfat|fat*|msdos)
                printf '%s\n' "$cand"
                return 0
                ;;
        esac
    done
    return 1
}

# Return the exact device mounted at $target.
device_of_path() {
    local target="$1" src
    src="$(findmnt -n -o SOURCE "$target" 2>/dev/null || true)"
    [[ -n "$src" ]] || return 1
    printf '%s\n' "$src"
}

# Derive the parent disk from a mounted device path.
# Handles /dev/sda2 -> /dev/sda and /dev/nvme0n1p2 -> /dev/nvme0n1.
# LVM / LUKS / mdadm devices are intentionally not handled here.
disk_of_path() {
    local src
    src="$(device_of_path "$1")" || return 1
    printf '%s\n' "$src" | sed -E 's/p?[0-9]+$//'
}

# On BIOS + GPT, grub-install refuses to use unreliable blocklists unless a
# BIOS Boot Partition (bios_grub flag) exists. Create one in the leading free
# space before the first partition if it is missing.
# Only called when the user explicitly chose BIOS mode; it modifies the
# partition table, so boot-repair.sh asks for confirmation first.
ensure_bios_grub() {
    local disk="$1" pttype free_start free_end new_part

    command -v parted >/dev/null || { echo "parted is missing" >&2; return 1; }
    [[ -b "$disk" ]] || { echo "not a block device: $disk" >&2; return 1; }

    pttype="$(blkid -p -s PTTYPE -o value "$disk" 2>/dev/null || true)"
    [[ "$pttype" == "gpt" ]] || return 0
    if parted -s "$disk" print 2>/dev/null | grep -qi 'bios_grub'; then
        return 0
    fi

    echo "GPT disk $disk has no BIOS Boot Partition; creating one in leading free space" >&2
    # parted -m prints the first free region (between the GPT header and the
    # first 1MiB-aligned partition) as: 1:34s:2047s:2014s:free;
    read -r free_start free_end <<< "$(
        parted -m -s "$disk" unit s print free 2>/dev/null |
            awk -F: '$NF ~ /^free;?$/ { gsub(/s/, "", $2); gsub(/s/, "", $3); print $2, $3; exit }'
    )"
    [[ -n "${free_start:-}" && -n "${free_end:-}" && $((free_end - free_start)) -ge 1024 ]] || {
        echo "no usable leading free space on $disk; create a 1-2MiB bios_grub partition manually" >&2
        return 1
    }

    parted -s -a none "$disk" unit s mkpart primary "${free_start}s" "${free_end}s" || return 1
    new_part="$(parted -m -s "$disk" unit s print | awk -F: -v s="${free_start}s" '$2 == s {print $1; exit}')"
    [[ -n "$new_part" ]] || { echo "cannot locate the new BIOS Boot Partition" >&2; return 1; }
    parted -s "$disk" set "$new_part" bios_grub on || return 1
    partprobe "$disk" 2>/dev/null || true
    udevadm settle 2>/dev/null || true
    echo "created BIOS Boot Partition on ${disk}${new_part}" >&2
}

# Install GRUB for UEFI using the removable fallback path.
# --removable writes EFI/BOOT/BOOTX64.EFI so the disk boots even if the
# firmware NVRAM entry was cleared or the disk is moved to another machine.
install_grub_uefi() {
    local root="$1" esp
    esp="$(esp_chroot_dir "$root")" || {
        echo "no FAT32 ESP mounted at ${root}/boot/efi or ${root}/boot" >&2
        echo "mount the ESP first, e.g. mount /dev/sda1 ${root}/boot/efi" >&2
        return 1
    }
    if (( ${#CHROOT_CMD[@]} == 0 )); then CHROOT_CMD=(arch-chroot "$root"); fi
    "${CHROOT_CMD[@]}" bash -c '
        set -e
        esp="$1"
        command -v grub-install >/dev/null || { echo "grub-install missing in target; pacman -S grub" >&2; exit 1; }
        grub-install --target=x86_64-efi --efi-directory="$esp" --removable --recheck
        if [[ ! -f "$esp/EFI/BOOT/BOOTX64.EFI" && -f "$esp/EFI/BOOT/grubx64.efi" ]]; then
            cp "$esp/EFI/BOOT/grubx64.efi" "$esp/EFI/BOOT/BOOTX64.EFI"
        fi
        [[ -f "$esp/EFI/BOOT/BOOTX64.EFI" ]] || {
            echo "EFI/BOOT/BOOTX64.EFI missing after grub-install" >&2
            exit 1
        }
    ' _ "$esp"
}

# Install GRUB for BIOS/Legacy on $disk.
# Does NOT call ensure_bios_grub automatically; boot-repair.sh asks first.
install_grub_bios() {
    local root="$1" disk="$2"
    [[ -b "$disk" ]] || { echo "not a block device: $disk" >&2; return 1; }
    if (( ${#CHROOT_CMD[@]} == 0 )); then CHROOT_CMD=(arch-chroot "$root"); fi
    "${CHROOT_CMD[@]}" bash -c '
        set -e
        disk="$1"
        command -v grub-install >/dev/null || { echo "grub-install missing in target; pacman -S grub" >&2; exit 1; }
        grub-install --target=i386-pc --recheck "$disk"
    ' _ "$disk"
}

# Regenerate /boot/grub/grub.cfg inside the target system.
# When prober=1, GRUB_DISABLE_OS_PROBER=false is enabled only for this run and
# /etc/default/grub is restored afterwards, so other distributions / Windows
# entries can be added to the menu without leaving permanent config edits.
rebuild_grub_menu() {
    local root="$1" prober="${2:-1}"
    if (( ${#CHROOT_CMD[@]} == 0 )); then CHROOT_CMD=(arch-chroot "$root"); fi
    "${CHROOT_CMD[@]}" bash -c '
        set -e
        prober="$1"
        command -v grub-mkconfig >/dev/null || { echo "grub-mkconfig missing in target; pacman -S grub" >&2; exit 1; }
        if [[ "$prober" == "1" ]]; then
            if command -v os-prober >/dev/null; then
                if [[ -f /etc/default/grub ]]; then
                    cp -a /etc/default/grub /etc/default/grub.boot-repair.bak
                    restore() { mv -f /etc/default/grub.boot-repair.bak /etc/default/grub; }
                    trap restore EXIT
                    sed -i -E "s/^[[:space:]]*#?[[:space:]]*GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=false/" /etc/default/grub
                    grep -q "^GRUB_DISABLE_OS_PROBER=" /etc/default/grub || \
                        echo "GRUB_DISABLE_OS_PROBER=false" >> /etc/default/grub
                else
                    echo "warning: /etc/default/grub missing, os-prober may stay disabled" >&2
                fi
            else
                echo "warning: os-prober not installed in target (pacman -S os-prober to detect Windows/other Linux)" >&2
            fi
        fi
        grub-mkconfig -o /boot/grub/grub.cfg
    ' _ "$prober"
}

# Append a single menuentry for the mounted target system to an existing
# grub.cfg. Does NOT run grub-install and does NOT regenerate grub.cfg, so
# every existing GRUB file and menu line stays byte-for-byte intact.
#
# Args: root_mount  grub_cfg_path  root_device  [boot_device]
#   boot_device is set when /boot is a separate partition.
# Return codes: 0 = appended (prints backup path), 2 = entry already exists,
#               1 = error.
append_boot_entry() {
    local root="$1" cfg="$2" rootdev="$3" bootdev="${4:-}"
    local root_uuid boot_uuid prefix kernel initrd base cand os_name title backup
    [[ -f "$cfg" ]] || { echo "grub.cfg not found: $cfg" >&2; return 1; }
    [[ -b "$rootdev" ]] || { echo "not a block device: $rootdev" >&2; return 1; }

    root_uuid="$(blkid -p -s UUID -o value "$rootdev" 2>/dev/null || true)"
    [[ -n "$root_uuid" ]] || root_uuid="$rootdev"
    if [[ -n "$bootdev" && "$bootdev" != "$rootdev" ]]; then
        boot_uuid="$(blkid -p -s UUID -o value "$bootdev" 2>/dev/null || true)"
        [[ -n "$boot_uuid" ]] || boot_uuid="$bootdev"
        prefix=""
    else
        boot_uuid="$root_uuid"
        prefix="/boot"
    fi

    if grep -Fq "# >>> boot-repair:root=${root_uuid}" "$cfg"; then
        return 2
    fi

    kernel=""
    for cand in "$root/boot/vmlinuz-linux" "$root/boot/vmlinuz-linux-lts" "$root/boot/vmlinuz-linux-zen"; do
        if [[ -f "$cand" ]]; then kernel="${cand##*/}"; break; fi
    done
    if [[ -z "$kernel" ]]; then
        while IFS= read -r cand; do
            if [[ -f "$cand" ]]; then kernel="${cand##*/}"; break; fi
        done < <(find "$root/boot" -maxdepth 1 -name 'vmlinuz-*' -printf '%p\n' 2>/dev/null | sort -V -r)
    fi
    [[ -n "$kernel" ]] || { echo "no vmlinuz-* kernel found in $root/boot" >&2; return 1; }

    base="${kernel#vmlinuz-}"
    initrd=""
    for cand in "$root/boot/initramfs-${base}.img" "$root/boot/initrd.img-${base}" "$root/boot/initramfs-linux.img"; do
        if [[ -f "$cand" ]]; then initrd="${cand##*/}"; break; fi
    done
    [[ -n "$initrd" ]] || { echo "no initramfs found for $kernel in $root/boot" >&2; return 1; }

    os_name="$(. "$root/etc/os-release" 2>/dev/null && printf '%s' "${PRETTY_NAME:-${NAME:-Linux}}" || printf 'Linux')"
    os_name="${os_name//\'/}"
    title="${os_name} (boot-repair, ${rootdev})"

    backup="${cfg}.boot-repair.bak.$(date +%Y%m%d%H%M%S)"
    [[ -e "$backup" ]] && backup="${backup}.$$"
    cp -a "$cfg" "$backup" || return 1

    {
        printf '\n'
        printf '# >>> boot-repair:root=%s >>>\n' "$root_uuid"
        printf "menuentry '%s' --class gnu-linux --class os {\n" "$title"
        printf '    search --no-floppy --fs-uuid --set=root %s\n' "$boot_uuid"
        printf '    linux %s/%s root=UUID=%s rw\n' "$prefix" "$kernel" "$root_uuid"
        printf '    initrd %s/%s\n' "$prefix" "$initrd"
        printf '}\n'
        printf '# <<< boot-repair:root=%s <<<\n' "$root_uuid"
    } >> "$cfg" || return 1

    printf '%s\n' "$backup"
}
