# English message catalog (fallback for universal-boot-repair).
# Keep values free of '|' and '!' when they appear in yad form fields or combo boxes.

UBR_MSG["app_name"]="Universal Boot Repair"
UBR_MSG["form_title"]="Universal Boot Repair - Partition Selection"
UBR_MSG["intro"]="WHAT IT DOES: Mount Linux on another disk, pick EFI, root (/), /boot and /home, then reinstall GRUB, rebuild the menu or append one boot entry. Runs from a Live ISO or any Linux, protecting the running system.
WARNING: Some actions overwrite EFI/BOOT/BOOTX64.EFI or the disk MBR; the wrong partition can make a system unbootable. Back up important data first.
PARTITION NAMES: Use a disk utility (GParted / GNOME Disks / 'lsblk -f') to verify exact device names, file systems and labels."

UBR_MSG["help_title"]="Detailed Options and Warnings"
UBR_MSG["help_lines"]="ACTIONS
1. Reinstall GRUB + rebuild menu: runs grub-install (overwrites EFI/BOOT/BOOTX64.EFI or the disk MBR) and then regenerates /boot/grub/grub.cfg. Use when GRUB itself is broken or missing.
2. Rebuild menu only: does NOT run grub-install and does NOT touch the EFI/MBR bootloader. Regenerates /boot/grub/grub.cfg from /etc/grub.d templates, keeping existing automatic entries and adding detected systems. Custom entries written directly into grub.cfg by hand will be lost.
3. Add boot entry only: leaves the existing GRUB bootloader and every existing menu line untouched. Appends one new menuentry for the selected root partition to the chosen grub.cfg, after creating a timestamped backup. Ideal when GRUB already boots and you only want to add another Linux.

BOOT MODE
- Auto: infer from the current boot (UEFI if /sys/firmware/efi exists, otherwise BIOS/Legacy).
- UEFI: install to the FAT32 EFI System Partition (ESP) mounted at /boot/efi or /boot, using the removable fallback path EFI/BOOT/BOOTX64.EFI.
- BIOS/Legacy: install to the disk MBR. On a GPT disk a 1-2 MiB bios_grub partition is required; the tool can create it in leading free space after confirmation (this changes the partition table).

SCAN BUTTON
The Scan button runs os-prober on the host to list other operating systems (Windows, other Linux) and enables os-prober for the next menu rebuild. Install os-prober first if it is missing.

SAFETY
The tool refuses to use the running system's /, /boot or /boot/efi. It never modifies mkinitcpio, users, sudoers, networking or installed packages. LUKS, Btrfs subvolumes, LVM, systemd-boot and Windows BCD are not supported yet."

UBR_MSG["warning_disk_tool"]="Verify partition names with a disk utility (GParted / GNOME Disks / 'lsblk -f') before confirming."
UBR_MSG["field_root"]="Root partition /"
UBR_MSG["field_esp"]="EFI partition FAT32"
UBR_MSG["field_boot"]="Separate /boot partition optional"
UBR_MSG["field_home"]="Separate /home partition optional"
UBR_MSG["field_mode"]="Boot mode"
UBR_MSG["field_action"]="Action"
UBR_MSG["field_cfg"]="Where to add the entry"
UBR_MSG["field_scan"]="Scan other systems"
UBR_MSG["field_help"]="Details and warnings"
UBR_MSG["none_option"]="None"
UBR_MSG["btn_cancel"]="Cancel"
UBR_MSG["btn_start"]="Start repair"
UBR_MSG["btn_scan"]="Scan other OS"
UBR_MSG["btn_help"]="Detailed help"

UBR_MSG["mode_auto"]="Auto - infer from current boot (recommended)"
UBR_MSG["mode_uefi"]="UEFI - write EFI/BOOT/BOOTX64.EFI on ESP"
UBR_MSG["mode_bios"]="BIOS/Legacy - write MBR, GPT needs bios_grub"

UBR_MSG["action_install"]="Reinstall GRUB + rebuild menu (overwrites ESP or MBR)"
UBR_MSG["action_menu"]="Rebuild GRUB menu only (keep bootloader, update entries)"
UBR_MSG["action_add"]="Add boot entry only (keep GRUB and existing menu, append one)"

UBR_MSG["cfg_host"]="Current system /boot/grub/grub.cfg (boots the mounted disk)"
UBR_MSG["cfg_target"]="Target system /boot/grub/grub.cfg (keep target menu)"

UBR_MSG["scan_title"]="Scan other operating systems"
UBR_MSG["scan_running"]="Running os-prober on the host..."
UBR_MSG["scan_found"]="Detected operating systems:"
UBR_MSG["scan_no_os"]="No other operating systems were detected. Check that the disks are attached and os-prober is installed."
UBR_MSG["scan_no_prober"]="os-prober is not installed on the host. Install it with 'pacman -S os-prober' (or the equivalent on your distribution) and click Scan again."
UBR_MSG["scan_popup_title"]="os-prober results"
UBR_MSG["scan_status_yes"]="Scanned - os-prober enabled"
UBR_MSG["scan_status_no"]="Not scanned - click Scan other OS"
UBR_MSG["scan_status_none"]="Scanned - no other OS found"

UBR_MSG["cli_title"]="Universal Boot Repair - terminal mode"
UBR_MSG["cli_pick_root"]="Select root partition /"
UBR_MSG["cli_pick_esp"]="Select EFI partition (FAT32, required for UEFI)"
UBR_MSG["cli_pick_boot"]="Select separate /boot partition (optional)"
UBR_MSG["cli_pick_home"]="Select separate /home partition (optional)"
UBR_MSG["cli_prompt_num"]="Enter number or device path"
UBR_MSG["cli_required_mark"]=" (required)"
UBR_MSG["cli_action_prompt"]="Action [1=reinstall GRUB + rebuild menu / 2=rebuild menu only / 3=add boot entry only] (default 1)"
UBR_MSG["cli_mode_prompt"]="Boot mode [auto/uefi/bios] (default auto)"
UBR_MSG["cli_cfg_prompt"]="Where to add the entry [1=current system /boot/grub/grub.cfg / 2=target system /boot/grub/grub.cfg] (default 1)"
UBR_MSG["cli_scan_prompt"]="Scan other operating systems with os-prober now? [y/N]"

UBR_MSG["err_no_partitions"]="no mountable partitions found"
UBR_MSG["err_lsblk_missing"]="lsblk is missing"
UBR_MSG["err_root_required"]="a root partition is required"
UBR_MSG["err_dev_not_found"]="cannot resolve selected partition"
UBR_MSG["err_not_block"]="not a block device"
UBR_MSG["err_already_mounted"]="%s is already mounted at %s; unmount it before continuing"
UBR_MSG["err_selection_failed"]="partition selection failed"
UBR_MSG["err_mount_failed"]="failed to mount selected partitions"
UBR_MSG["err_invalid_mode"]="invalid mode"
UBR_MSG["err_invalid_action"]="invalid action"
UBR_MSG["err_invalid_ui"]="invalid --ui"
UBR_MSG["err_invalid_cfg"]="invalid --grub-cfg"
UBR_MSG["err_tool_missing"]="missing (install util-linux and parted)"
UBR_MSG["err_no_chroot"]="neither arch-chroot nor chroot found"
UBR_MSG["err_lib_missing"]="library directory not found"
UBR_MSG["err_root_priv_required"]="root privileges required; re-run with sudo or pkexec"
UBR_MSG["err_unknown_opt"]="unknown option (try --help)"
UBR_MSG["err_running_root"]="Refusing to repair the currently running system's / as a target"
UBR_MSG["err_running_dev"]="Refusing to operate: %s is in use by the currently running system. Select partitions on another disk."
UBR_MSG["err_no_esp"]="no FAT32 ESP found at /boot/efi or /boot; select a FAT32 EFI partition"
UBR_MSG["err_no_disk"]="cannot determine BIOS target disk; pass --disk /dev/sdX"
UBR_MSG["err_no_kernel"]="no kernel/initramfs found in the target /boot; cannot build a boot entry. Use reinstall/menu action or check the /boot partition."
UBR_MSG["err_no_grub_cfg"]="GRUB menu file not found"
UBR_MSG["err_entry_exists"]="a boot-repair entry for this root UUID already exists in %s; nothing was added"
UBR_MSG["err_cancelled"]="cancelled by user"
UBR_MSG["err_grub_mkconfig"]="grub-mkconfig failed"
UBR_MSG["err_no_prober_target"]="os-prober is not installed in the target (pacman -S os-prober to detect Windows/other Linux)"
UBR_MSG["err_dry_root_guard"]="Refusing to target the running system's /"

UBR_MSG["log_target_root"]="target root"
UBR_MSG["log_mode"]="mode"
UBR_MSG["log_esp"]="ESP"
UBR_MSG["log_bios_disk"]="BIOS target disk"
UBR_MSG["log_cfg_file"]="GRUB menu file"
UBR_MSG["log_done"]="done"
UBR_MSG["log_dry_install_uefi"]="[dry-run] chroot: grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck"
UBR_MSG["log_dry_install_bios"]="[dry-run] chroot: grub-install --target=i386-pc --recheck <DISK>"
UBR_MSG["log_dry_menu"]="[dry-run] chroot: grub-mkconfig -o /boot/grub/grub.cfg"
UBR_MSG["log_dry_add"]="[dry-run] append menuentry to"
UBR_MSG["log_added_entry"]="appended boot entry to %s (backup: %s)"

UBR_MSG["confirm_uefi"]="Reinstall UEFI GRUB to %s? This overwrites EFI/BOOT/BOOTX64.EFI."
UBR_MSG["confirm_bios"]="Reinstall BIOS GRUB to %s? This overwrites the MBR / BIOS Boot Partition."
UBR_MSG["confirm_same_disk"]="Target disk %s is the same disk as the running system. Overwriting the MBR may affect the current system's boot. Continue?"
UBR_MSG["confirm_bios_grub"]="GPT disk %s has no bios_grub partition. Create one in the leading free space? This modifies the partition table."
UBR_MSG["confirm_add"]="Append a new boot entry for %s to %s? Existing GRUB files and menu entries will be kept; a backup will be created."

UBR_MSG["info_install_done"]="GRUB bootloader and boot menu have been repaired. Reboot to verify."
UBR_MSG["info_menu_done"]="/boot/grub/grub.cfg has been rebuilt (EFI/MBR bootloader untouched). Reboot to verify."
UBR_MSG["info_add_done"]="A new boot entry was appended to the GRUB menu. Existing entries were kept; reboot to verify."

UBR_MSG["usage_header"]="Usage: %s [options]"
UBR_MSG["usage_desc"]="Default (no --root): open the partition picker, mount selected partitions, repair GRUB, then unmount everything."
UBR_MSG["usage_options"]="  --root DIR       Use an already-mounted target root (skips partition picker)
  --esp DEV        ESP device to mount under --root/boot/efi (with --root)
  --boot DEV       /boot device to mount under --root/boot (with --root)
  --home DEV       /home device to mount under --root/home (with --root)
  --mode MODE      auto | uefi | bios (overrides picker)
  --action ACTION  install | menu | add (add appends a menuentry only)
  --grub-cfg FILE  grub.cfg to append to for --action add (default: host /boot/grub/grub.cfg)
  --disk DEV       Target disk for BIOS mode (default: derived from root partition)
  --ui BACKEND     auto | yad | zenity | cli
  --lang LANG      UI language: en | zh_CN | zh_TW (default: from system locale)
  --yes            Skip confirmation prompts
  --dry-run        Print the plan without mounting or writing
  -h, --help       Show this help"
UBR_MSG["usage_footer"]="Runs from any Linux environment; elevates automatically via pkexec or sudo.
Refuses to modify the currently running system's own root / boot / ESP.
GUI needs: pacman -S yad  (or zenity)."

UBR_MSG["inline_mode"]="BOOT MODE - Auto: infer from current boot (recommended); UEFI: write EFI/BOOT/BOOTX64.EFI on ESP\nBIOS/Legacy: write MBR (GPT disks need a bios_grub partition, modifying the partition table)."
UBR_MSG["inline_action"]="ACTION - Reinstall GRUB + rebuild menu: overwrite ESP/MBR; Rebuild menu only: keep bootloader, regenerate grub.cfg\nAdd boot entry only: keep GRUB and existing menu, append one menuentry."
UBR_MSG["inline_action2"]="BOTTOM BUTTONS - 'Overwrite repair (select EFI)' runs the install/menu action chosen above; 'Add repair (select EFI)' always appends one boot entry without touching existing GRUB."
UBR_MSG["inline_cfg"]="ENTRY LOCATION - Used by 'Add boot entry only': Current system = this host's /boot/grub/grub.cfg (boots the other disk)\nTarget system = the mounted system's grub.cfg."
UBR_MSG["inline_help"]="DETAILS AND WARNINGS - Click the button below for full option explanations, overwrite risks, partition-name checks and safety limits."
UBR_MSG["btn_overwrite"]="Overwrite repair (select EFI)"
UBR_MSG["btn_add"]="Add repair (select EFI)"
UBR_MSG["err_efi_required"]="UEFI mode requires an EFI partition (FAT32). Select one in the EFI partition drop-down above."

UBR_MSG["log_target_distro"]="Target distro: %s (%s)"
UBR_MSG["warn_secure_boot"]="Secure Boot is enabled on this host. On Ubuntu/Debian targets an unsigned BOOTX64.EFI may be rejected by firmware; a signed shim from the ESP will be used when available."
