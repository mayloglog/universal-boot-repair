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
# UBR_TARGET_FAMILY (arch|debian|fedora) comes from lib/distro.sh and adapts
# GRUB commands, menu paths and missing-package hints to the target distro.
CHROOT_CMD=()

# Run a shell snippet in the target system. When ROOT is "/" (repairing the
# running system itself), execute directly instead of arch-chroot/chroot.
_run_in_target() {
    local root="$1" script="$2"
    shift 2
    if [[ "$root" == "/" ]]; then
        CHROOT_CMD=()
        bash -c "$script" _ "$@"
    else
        if (( ${#CHROOT_CMD[@]} == 0 )); then CHROOT_CMD=(arch-chroot "$root"); fi
        "${CHROOT_CMD[@]}" bash -c "$script" _ "$@"
    fi
}

if [[ -z "${UBR_TARGET_FAMILY:-}" ]]; then
    # shellcheck source=distro.sh
    source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/distro.sh"
fi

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
# Args: root  [secure_boot=0|1]
# Secure Boot shim handling comes from the active platform adapter via
# ubr_target_secure_boot_script() (see debian/debian-distro.sh).
install_grub_uefi() {
    local root="$1" sb="${2:-0}" esp hint sb_script install_cmd uefi_script
    esp="$(esp_chroot_dir "$root")" || {
        echo "no FAT32 ESP mounted at ${root}/boot/efi or ${root}/boot" >&2
        echo "mount the ESP first, e.g. mount /dev/sda1 ${root}/boot/efi" >&2
        return 1
    }
    hint="$(ubr_target_grub_hint)"
    install_cmd="$(ubr_target_grub_install_cmd)"
    sb_script=""
    if (( sb == 1 )); then sb_script="$(ubr_target_secure_boot_script)"; fi
    uefi_script="$(ubr_target_uefi_install_script)"
    _run_in_target "$root" '
        set -e
        esp="$1" sb="$2" hint="$3" sb_script="$4" install_cmd="$5" uefi_script="$6"
        if [[ -n "$uefi_script" ]]; then
            bash -c "$uefi_script" _ "$esp" "$sb" "$hint"
        else
            command -v "$install_cmd" >/dev/null || { echo "$install_cmd missing in target; $hint" >&2; exit 1; }
            "$install_cmd" --target=x86_64-efi --efi-directory="$esp" --removable --recheck
            if [[ "$sb" == "1" && -n "$sb_script" ]]; then
                bash -c "$sb_script" _ "$esp"
            fi
        fi
        if [[ ! -f "$esp/EFI/BOOT/BOOTX64.EFI" && -f "$esp/EFI/BOOT/grubx64.efi" ]]; then
            cp "$esp/EFI/BOOT/grubx64.efi" "$esp/EFI/BOOT/BOOTX64.EFI"
        fi
        [[ -f "$esp/EFI/BOOT/BOOTX64.EFI" ]] || {
            echo "EFI/BOOT/BOOTX64.EFI missing after GRUB installation" >&2
            exit 1
        }
    ' _ "$esp" "$sb" "$hint" "$sb_script" "$install_cmd" "$uefi_script"
}

# Install GRUB for BIOS/Legacy on $disk.
# Does NOT call ensure_bios_grub automatically; boot-repair.sh asks first.
install_grub_bios() {
    local root="$1" disk="$2" hint install_cmd
    [[ -b "$disk" ]] || { echo "not a block device: $disk" >&2; return 1; }
    hint="$(ubr_target_grub_hint)"
    install_cmd="$(ubr_target_grub_install_cmd)"
    _run_in_target "$root" '
        set -e
        disk="$1" hint="$2" install_cmd="$3"
        command -v "$install_cmd" >/dev/null || { echo "$install_cmd missing in target; $hint" >&2; exit 1; }
        "$install_cmd" --target=i386-pc --recheck "$disk"
    ' _ "$disk" "$hint" "$install_cmd"
}

# Regenerate the GRUB menu inside the target system.
# The actual generator command comes from the active platform adapter via
# ubr_target_menu_cmd() (update-grub on Debian/Ubuntu, grub-mkconfig on Arch,
# grub2-mkconfig -o /boot/grub2/grub.cfg on Fedora/RHEL).
# When prober=1, GRUB_DISABLE_OS_PROBER=false is enabled only for this run and
# /etc/default/grub is restored afterwards, so other distributions / Windows
# entries can be added to the menu without leaving permanent config edits.
rebuild_grub_menu() {
    local root="$1" prober="${2:-1}" hint prober_hint menu_cmd
    hint="$(ubr_target_grub_hint)"
    prober_hint="$(ubr_target_prober_hint)"
    menu_cmd="$(ubr_target_menu_cmd)"
    _run_in_target "$root" '
        set -e
        prober="$1" hint="$2" prober_hint="$3" menu_cmd="$4"
        if ! command -v grub2-mkconfig >/dev/null && ! command -v grub-mkconfig >/dev/null && ! command -v update-grub >/dev/null; then
            echo "grub-mkconfig / grub2-mkconfig missing in target; $hint" >&2
            exit 1
        fi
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
                echo "warning: os-prober not installed in target ($prober_hint to detect Windows/other Linux)" >&2
            fi
        fi
        bash -c "$menu_cmd"
    ' _ "$prober" "$hint" "$prober_hint" "$menu_cmd"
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

    kernel="$(ubr_target_find_kernel "$root" || true)"
    [[ -n "$kernel" ]] || { echo "no vmlinuz-* kernel found in $root/boot" >&2; return 1; }
    initrd="$(ubr_target_find_initrd "$root" "$kernel" || true)"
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
