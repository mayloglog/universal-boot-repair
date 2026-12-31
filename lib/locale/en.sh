# English message catalog (fallback for universal-boot-repair).
# Keep values free of '|' when they appear in GTK panel form output or delimited configs.

UBR_MSG["app_name"]="Universal Boot Repair"
UBR_MSG["form_title"]="Universal Boot Repair - Partition Selection"
UBR_MSG["intro"]="WHAT IT DOES: Mount Linux on another disk, pick EFI, root (/), /boot and /home, then reinstall GRUB, rebuild the menu or append one boot entry. Runs from a Live ISO or any Linux, protecting the running system.
WARNING: Some actions overwrite EFI/BOOT/BOOTX64.EFI or the disk MBR; the wrong partition can make a system unbootable. Back up important data first.
PARTITION NAMES: Use a disk utility (GParted / GNOME Disks / 'lsblk -f') to verify exact device names, file systems and labels.
EFI INSPECTOR & BOOT ORDER: The left pane lists this machine's UEFI boot entries in BootOrder (read-only); 'Move up', 'Move down', 'Set default', 'Timeout' and 'Update GRUB' call native efibootmgr / GRUB commands to manage the local firmware order and menu. 'Inspect EFI boot entries' opens the ESP file inspector with BOOTICE-style property details."

UBR_MSG["help_title"]="Detailed Options and Warnings"
UBR_MSG["help_lines"]="ACTIONS
1. Reinstall GRUB + rebuild menu: runs the GRUB installer (overwrites EFI/BOOT/BOOTX64.EFI or the disk MBR) and then regenerates grub.cfg. Use when GRUB itself is broken or missing.
2. Rebuild menu only: does NOT run the GRUB installer and does NOT touch the EFI/MBR bootloader. Regenerates grub.cfg from /etc/grub.d templates, keeping existing automatic entries and adding detected systems. Custom entries written directly into grub.cfg by hand will be lost.
3. Add boot entry only: leaves the existing GRUB bootloader and every existing menu line untouched. Appends one new menuentry for the selected root partition to the chosen grub.cfg, after creating a timestamped backup. Ideal when GRUB already boots and you only want to add another Linux.

BOOT MODE
- Auto: infer from the current boot (UEFI if /sys/firmware/efi exists, otherwise BIOS/Legacy).
- UEFI: install to the FAT32 EFI System Partition (ESP) mounted at /boot/efi or /boot, using the removable fallback path EFI/BOOT/BOOTX64.EFI.
- BIOS/Legacy: install to the disk MBR. On a GPT disk a 1-2 MiB bios_grub partition is required; the tool can create it in leading free space after confirmation (this changes the partition table).

SCAN BUTTON
The Scan button runs os-prober on the host to list other operating systems (Windows, other Linux) and enables os-prober for the next menu rebuild. Install os-prober first if it is missing.

EFI INSPECTOR (READ-ONLY)
The left pane of the main window permanently lists boot entries already stored on the detected EFI partition (Windows Boot Manager, GRUB, shim, systemd-boot, UEFI fallback BOOTX64.EFI, BCD menu titles and firmware entries). The bottom 'Inspect EFI boot entries' button opens the same list for another EFI partition; select an entry and click Properties to view its boot device, partition, GUID, boot file and system path. Everything is read-only and never modifies the EFI partition.

UEFI BOOT ORDER & GRUB MANAGEMENT (BOOTICE-STYLE)
'Move up', 'Move down', 'Set default' and 'Timeout' call native efibootmgr to modify this machine's firmware BootOrder and Timeout; 'Update GRUB' calls the local update-grub / grub-mkconfig / grub2-mkconfig to rebuild the host menu. These buttons affect only the currently running system (unlike cross-disk repair), so make sure the local boot is healthy before using them. On non-UEFI systems or without efibootmgr, a clear error is shown.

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

UBR_MSG["cfg_host"]="Current system grub.cfg (boots the mounted disk)"
UBR_MSG["cfg_target"]="Target system grub.cfg (keep target menu)"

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
UBR_MSG["cli_cfg_prompt"]="Where to add the entry [1=current system grub.cfg / 2=target system grub.cfg] (default 1)"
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
UBR_MSG["err_no_platform"]="platform adapter for the target distro is missing"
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
UBR_MSG["err_grub_mkconfig"]="GRUB menu rebuild failed"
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
UBR_MSG["log_dry_menu"]="[dry-run] chroot: regenerate GRUB menu"
UBR_MSG["log_dry_add"]="[dry-run] append menuentry to"
UBR_MSG["log_added_entry"]="appended boot entry to %s (backup: %s)"

UBR_MSG["confirm_uefi"]="Reinstall UEFI GRUB to %s? This overwrites EFI/BOOT/BOOTX64.EFI."
UBR_MSG["confirm_bios"]="Reinstall BIOS GRUB to %s? This overwrites the MBR / BIOS Boot Partition."
UBR_MSG["confirm_same_disk"]="Target disk %s is the same disk as the running system. Overwriting the MBR may affect the current system's boot. Continue?"
UBR_MSG["confirm_bios_grub"]="GPT disk %s has no bios_grub partition. Create one in the leading free space? This modifies the partition table."
UBR_MSG["confirm_add"]="Append a new boot entry for %s to %s? Existing GRUB files and menu entries will be kept; a backup will be created."
UBR_MSG["warn_running"]="WARNING: targeting the currently running system's own EFI/GRUB; changes take effect on this machine."
UBR_MSG["confirm_running"]="You selected the currently running system's EFI/GRUB. Modifying it can make this machine unbootable. Back up your ESP and GRUB config first. Continue?"

UBR_MSG["info_install_done"]="GRUB bootloader and boot menu have been repaired. Reboot to verify."
UBR_MSG["info_menu_done"]="grub.cfg has been rebuilt (EFI/MBR bootloader untouched). Reboot to verify."
UBR_MSG["info_add_done"]="A new boot entry was appended to the GRUB menu. Existing entries were kept; reboot to verify."

UBR_MSG["usage_header"]="Usage: %s [options]"
UBR_MSG["usage_desc"]="Default (no --root): open the partition picker, mount selected partitions, repair GRUB, then unmount everything."
UBR_MSG["usage_options"]="  --root DIR       Use an already-mounted target root (skips partition picker)
  --esp DEV        ESP device to mount under --root/boot/efi (with --root)
  --boot DEV       /boot device to mount under --root/boot (with --root)
  --home DEV       /home device to mount under --root/home (with --root)
  --mode MODE      auto | uefi | bios (overrides picker)
  --action ACTION  install | menu | add (add appends a menuentry only)
  --grub-cfg FILE  grub.cfg to append to for --action add (default: host grub.cfg)
  --disk DEV       Target disk for BIOS mode (default: derived from root partition)
  --ui BACKEND     auto | gtk | cli
  --lang LANG      UI language: en | zh_CN | zh_TW (default: from system locale)
  --yes            Skip confirmation prompts
  --allow-running  Allow targeting the running system's own EFI/GRUB (--root /) without the extra warning prompt
  --dry-run        Print the plan without mounting or writing
  -h, --help       Show this help"
UBR_MSG["usage_footer"]="Runs from any Linux environment; elevates automatically via pkexec or sudo.
Can repair the running system's own EFI/GRUB or another disk's target; confirms before touching the running system.
GUI needs: PyGObject + GTK3 (Arch: python-gobject gtk3; Debian: python3-gi gir1.2-gtk-3.0; Fedora: python3-gobject gtk3)."

UBR_MSG["inline_mode"]="BOOT MODE - Auto: infer from current boot (recommended); UEFI: write EFI/BOOT/BOOTX64.EFI on ESP\nBIOS/Legacy: write MBR (GPT disks need a bios_grub partition, modifying the partition table)."
UBR_MSG["inline_action"]="ACTION - Reinstall GRUB + rebuild menu: overwrite ESP/MBR; Rebuild menu only: keep bootloader, regenerate grub.cfg\nAdd boot entry only: keep GRUB and existing menu, append one menuentry."
UBR_MSG["inline_action2"]="BOTTOM BUTTONS - 'Add repair (select EFI)' always appends one boot entry without touching existing GRUB. Overwrite repair has been removed; install/menu are available only via the CLI --action option."
UBR_MSG["inline_cfg"]="ENTRY LOCATION - Used by 'Add boot entry only': Current system = this host's grub.cfg (boots the other disk)\nTarget system = the mounted system's grub.cfg."
UBR_MSG["inline_help"]="DETAILS AND WARNINGS - Click the button below for full option explanations, overwrite risks, partition-name checks and safety limits."
UBR_MSG["btn_overwrite"]="Overwrite repair (select EFI)"
UBR_MSG["btn_add"]="Add repair (select EFI)"
UBR_MSG["err_efi_required"]="UEFI mode requires an EFI partition (FAT32). Select one in the EFI partition drop-down above."

UBR_MSG["log_target_distro"]="Target distro: %s (%s)"
UBR_MSG["warn_secure_boot"]="Secure Boot is enabled on this host. On Ubuntu/Debian targets an unsigned BOOTX64.EFI may be rejected by firmware; a signed shim from the ESP will be used when available."

# EFI boot entry browser (BOOTICE-style read-only inspector)
UBR_MSG["btn_efi_entries"]="Inspect EFI boot entries"
UBR_MSG["efi_title"]="EFI partition - existing boot entries"
UBR_MSG["efi_part_summary"]="Device: %s | Size: %s | FS: %s | UUID: %s | Disk: %s"
UBR_MSG["efi_col_title"]="Boot entry"
UBR_MSG["efi_col_type"]="Type"
UBR_MSG["efi_col_file"]="Boot file"
UBR_MSG["efi_col_part"]="Partition / GUID"
UBR_MSG["efi_btn_props"]="Properties"
UBR_MSG["efi_btn_back"]="Back to list"
UBR_MSG["efi_prop_window"]="Boot entry properties"
UBR_MSG["efi_prop_device"]="Boot device"
UBR_MSG["efi_prop_partition"]="Boot partition"
UBR_MSG["efi_prop_devfile"]="Device file"
UBR_MSG["efi_prop_guid"]="GUID"
UBR_MSG["efi_prop_title"]="Menu title"
UBR_MSG["efi_prop_file"]="Boot file"
UBR_MSG["efi_prop_path"]="System path"
UBR_MSG["efi_prop_type"]="System type"
UBR_MSG["efi_prop_note"]="Note"
UBR_MSG["efi_no_dev"]="No EFI partition selected (%s). Pick a FAT32 EFI partition first."
UBR_MSG["efi_scan_failed"]="Cannot read boot entries from %s (mount read-only failed)."
UBR_MSG["efi_no_entries"]="No boot entries found on the selected EFI partition.\n%s"
UBR_MSG["efi_view_prompt"]="Inspect existing boot entries on the selected EFI partition?"

# BOOTICE-style UEFI boot order / GRUB management (native commands)
UBR_MSG["btn_close"]="Close"
UBR_MSG["btn_ok"]="OK"
UBR_MSG["efi_bm_title"]="UEFI Boot Order & GRUB"
UBR_MSG["efi_bm_up"]="↑"
UBR_MSG["efi_bm_down"]="↓"
UBR_MSG["efi_bm_default"]="Default"
UBR_MSG["efi_bm_timeout"]="Timeout"
UBR_MSG["efi_bm_update_grub"]="Update GRUB/EFI"
UBR_MSG["efi_tab_uefi"]="UEFI"
UBR_MSG["efi_tab_grub"]="GRUB"
UBR_MSG["efi_tab_active"]="● %s"
UBR_MSG["efi_grub_title"]="GRUB Boot Menu"
UBR_MSG["efi_grub_no_cfg"]="No grub.cfg found"
UBR_MSG["efi_grub_entry_tag"]="GRUB"
UBR_MSG["efi_grub_timeout_title"]="Set GRUB menu timeout (staged)"
UBR_MSG["efi_grub_timeout_prompt"]="Current timeout: %s s. Enter new timeout in seconds (0 = no wait). It takes effect after clicking 'Update GRUB/EFI':"
UBR_MSG["efi_bm_default_tag"]="default"
UBR_MSG["efi_bm_timeout_title"]="Set UEFI boot menu timeout (staged)"
UBR_MSG["efi_bm_timeout_prompt"]="Current timeout: %s s. Enter new timeout in seconds (0 = no wait). It takes effect after clicking 'Update GRUB/EFI':"
UBR_MSG["efi_bm_ok"]="Done: %s\n%s"
UBR_MSG["efi_bm_fail"]="Failed: %s\n%s"
UBR_MSG["efi_bm_no_selection"]="Select a boot entry in the left pane first."
UBR_MSG["efi_bm_not_efi"]="This system did not boot in UEFI mode; firmware boot order cannot be managed."
UBR_MSG["efi_bm_no_tool"]="efibootmgr is missing. Install it first (apt install efibootmgr / pacman -S efibootmgr / dnf install efibootmgr)."
UBR_MSG["efi_bm_read_failed"]="Cannot read UEFI boot entries with efibootmgr."
UBR_MSG["efi_bm_write_failed"]="Failed to write UEFI boot configuration (efibootmgr)."
UBR_MSG["efi_bm_not_in_order"]="Boot entry %s is not in BootOrder."
UBR_MSG["efi_bm_boundary"]="Already at the first or last position; cannot move further."
UBR_MSG["efi_bm_bad_timeout"]="Invalid timeout: %s (expected an integer 0-65535)."
UBR_MSG["efi_bm_no_grub"]="None of update-grub / grub2-mkconfig / grub-mkconfig was found."
UBR_MSG["efi_bm_staged_order"]="Staged boot order: %s\nClick 'Update GRUB/EFI' to commit."
UBR_MSG["efi_bm_staged_default"]="Staged default entry: %s\nClick 'Update GRUB/EFI' to commit."
UBR_MSG["efi_bm_staged_timeout"]="Staged timeout: %s s\nClick 'Update GRUB/EFI' to commit."
UBR_MSG["efi_bm_no_pending"]="No pending changes."
UBR_MSG["efi_bm_committed_order"]="Committed boot order: %s"
UBR_MSG["efi_bm_committed_timeout"]="Committed timeout: %s s"
UBR_MSG["efi_bm_hide_menu"]="Hide GRUB menu"
UBR_MSG["efi_bm_staged_hidden_on"]="Staged: hide the GRUB menu; click 'Update GRUB/EFI' to apply."
UBR_MSG["efi_bm_staged_hidden_off"]="Staged: show the GRUB menu; click 'Update GRUB/EFI' to apply."
UBR_MSG["efi_bm_committed_hidden_hide"]="GRUB menu: hidden (hold Shift at boot to show)"
UBR_MSG["efi_bm_committed_hidden_show"]="GRUB menu: shown"
UBR_MSG["efi_bm_local_nvram_pending"]="Note: local UEFI NVRAM still has staged changes. Switch to the UEFI view and click 'Update GRUB/EFI' to apply them."
UBR_MSG["efi_bm_commit_title"]="Update GRUB/EFI"
UBR_MSG["efi_bm_commit_ok"]="GRUB and EFI changes committed:\n%s"
UBR_MSG["efi_bm_commit_fail"]="Commit failed:\n%s"
UBR_MSG["efi_bm_only_uefi"]="This action is unavailable in the current view. Select a boot entry first."
UBR_MSG["btn_pick_esp"]="Select EFI Partition"
UBR_MSG["efi_pick_title"]="Select target EFI partition"
UBR_MSG["efi_pick_prompt"]="Choose the EFI partition to manage (GRUB entries on another disk can be inspected and edited):"
UBR_MSG["efi_pick_none"]="No FAT/FAT32 EFI partitions were found."
UBR_MSG["efi_pick_current"]="Current target: %s"
UBR_MSG["efi_pick_reset"]="This system"
UBR_MSG["efi_esp_not_found"]="EFI partition is unavailable: %s"
UBR_MSG["efi_esp_readonly"]="EFI partition %s is mounted read-only at %s and cannot be written."
UBR_MSG["efi_esp_mount_failed"]="Cannot mount EFI partition %s read-write."
UBR_MSG["efi_grub_detail_title"]="GRUB entry details and editing"
UBR_MSG["efi_grub_detail_config"]="Config: %s (lines %s-%s)"
UBR_MSG["efi_grub_detail_name"]="Menu title"
UBR_MSG["efi_grub_detail_linux"]="linux line (kernel and parameters)"
UBR_MSG["efi_grub_detail_initrd"]="initrd line"
UBR_MSG["efi_grub_detail_extra"]="Other menu statements (GRUB syntax, may be empty)"
UBR_MSG["efi_grub_detail_saved"]="Saved GRUB entry: %s"
UBR_MSG["efi_grub_detail_failed"]="Failed to save GRUB entry: %s"
UBR_MSG["efi_grub_detail_no_cfg"]="No editable GRUB configuration found."
UBR_MSG["efi_detail_title"]="UEFI boot entry details"
UBR_MSG["efi_detail_body"]="Boot number: %s
Name: %s
Active: %s
Device path: %s

UEFI firmware entries are stored in this machine's NVRAM; use the bottom toolbar to reorder or set the timeout."
UBR_MSG["efi_bm_edit"]="Edit entry"
UBR_MSG["efi_bm_delete"]="Delete"
UBR_MSG["efi_bm_delete_title"]="Delete boot entry"
UBR_MSG["efi_bm_delete_prompt"]="Delete '%s'?\nThis takes effect only after clicking 'Update GRUB/EFI'; click Cancel to restore."
UBR_MSG["efi_bm_staged_delete"]="Marked for deletion: %s\nThis takes effect only after clicking 'Update GRUB/EFI'; click Cancel to restore."
UBR_MSG["efi_bm_deleted_tag"]="pending delete"
UBR_MSG["efi_bm_restored"]="Restored: %s"
UBR_MSG["efi_bm_deleted"]="Deleted: %s"
UBR_MSG["efi_bm_delete_failed"]="Failed to delete boot entry: %s"
UBR_MSG["efi_bm_no_delete"]="At least one boot entry must remain; cannot delete all entries."
UBR_MSG["btn_backup"]="Backup GRUB/EFI"
UBR_MSG["btn_restore"]="Restore GRUB/EFI"
UBR_MSG["backup_title"]="Backup GRUB/EFI"
UBR_MSG["backup_restore_title"]="Restore GRUB/EFI"
UBR_MSG["backup_default_name"]="boot-repair-backup.tar.gz"
UBR_MSG["backup_no_path"]="No backup file path was specified."
UBR_MSG["backup_write_failed"]="Failed to write backup archive: %s"
UBR_MSG["backup_no_file"]="Backup file not found: %s"
UBR_MSG["backup_bad_file"]="Not a valid boot-repair backup archive (manifest missing)."
UBR_MSG["backup_ok"]="Backup created: %s\nIncludes EFI bootloader files, UEFI firmware boot entries and GRUB configuration."
UBR_MSG["backup_inspect_created"]="Created: %s"
UBR_MSG["backup_inspect_target"]="Target: %s; ESP: %s (PARTUUID %s)"
UBR_MSG["backup_inspect_counts"]="UEFI firmware entries: %s; GRUB config files: %s"
UBR_MSG["backup_inspect_order"]="BootOrder: %s; Timeout: %s"
UBR_MSG["backup_restore_prompt"]="Restore EFI boot files, UEFI firmware boot entries and GRUB configuration from this backup?\n\n%s\n\nCurrent files will be saved as .ubr-bak first. Continue?"
UBR_MSG["backup_restore_ok"]="Restore finished:/n%s/nReboot to verify boot entries."
UBR_MSG["backup_restored_file"]="Restored: %s"
UBR_MSG["backup_restore_failed"]="Failed to restore: %s"
UBR_MSG["backup_no_efi"]="Not a UEFI system; firmware boot entries were skipped."
UBR_MSG["backup_nvram_created"]="Recreated firmware entry: %s"
UBR_MSG["backup_nvram_failed"]="Failed to recreate firmware entry: %s"
UBR_MSG["backup_nvram_skipped"]="Skipped firmware entry that cannot be recreated automatically: %s"
UBR_MSG["backup_nvram_order"]="Restored BootOrder: %s"
UBR_MSG["backup_nvram_timeout"]="Restored Timeout: %s s"
UBR_MSG["backup_restored_efi_count"]="Restored EFI boot files: %s"

UBR_MSG["efi_bm_disable_esp_title"]="Deleting UEFI boot entries"
UBR_MSG["efi_bm_disable_esp_prompt"]="Some motherboards rescan the EFI partition at boot and recreate deleted boot entries.\nTo prevent this, move the matching EFI boot files to a backup directory on another filesystem before deleting the NVRAM entry."
UBR_MSG["efi_bm_disable_esp_check"]="Also back up and remove ESP boot files (prevent firmware rebuild)"
UBR_MSG["efi_bm_disable_esp_dir"]="Backup directory"
UBR_MSG["efi_bm_disable_esp_browse"]="Browse..."
UBR_MSG["efi_bm_disable_esp_need_dir"]="Please choose an existing writable backup directory outside the EFI partition."
UBR_MSG["efi_bm_disable_esp_failed"]="Failed to disable ESP boot files:/n%s"
UBR_MSG["efi_disable_bad_args"]="Usage: efi-disable.sh --backup-dir DIR --bootnum BootXXXX ..."
UBR_MSG["efi_disable_bad_dir"]="Backup directory does not exist or is not writable: %s"
UBR_MSG["efi_disable_no_blkid"]="blkid is required to locate the EFI partition"
UBR_MSG["efi_disable_no_sha256"]="sha256sum is required to verify backups"
UBR_MSG["efi_disable_in_esp"]="The backup directory must not be inside the EFI partition"
UBR_MSG["efi_disable_no_match"]="No EFI boot loader path could be resolved for the selected entries"
UBR_MSG["efi_disable_esp_mount"]="Could not locate or mount the EFI partition (UUID %s)"
UBR_MSG["efi_disable_nothing"]="No ESP boot files found to disable"
UBR_MSG["efi_disable_no_space"]="Not enough free space in backup directory: %s"
UBR_MSG["efi_disable_copy_failed"]="Failed to back up %s"
UBR_MSG["efi_disable_verify_failed"]="Backup checksum mismatch for %s"
UBR_MSG["efi_disable_done"]="Disabled %s ESP boot file(s); backup saved to %s"
