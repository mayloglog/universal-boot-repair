# universal-boot-repair

> [简体中文说明](docs/README.zh-CN.md) | English | [User Guide](docs/USER-GUIDE.md) | [ESP cleanup guide (zh-CN)](docs/ESP-CLEANUP.zh-CN.md) | [Troubleshooting notes (zh-CN)](docs/PITFALLS.zh-CN.md)

> **Universal Boot Repair** repairs GRUB for target systems of the **Arch / Manjaro**, **Ubuntu / Debian / Linux Mint** and **Fedora / RHEL / CentOS / Rocky / AlmaLinux** families. It runs from any Linux environment (Live ISO or an installed system) and supports automatic language switching between English, Simplified Chinese and Traditional Chinese. LUKS unlocking, Btrfs subvolume discovery, LVM and Windows BCD repair are not supported yet.

> **Inspiration and status:** This project is inspired by **BOOTICE**'s BCD editing features, and its interface layout references **BOOTICE**. **The project still needs extensive testing; at present only the UI (and its staging / commit workflow) has been completed.** Always back up your EFI partition and GRUB configuration before writing changes.

## What can it do?

Once installed on the local machine or running from a Live CD, you can manage GRUB/UEFI visually.
A typical scenario is **repairing GRUB boot entries overwritten by a Windows automatic update from a Live CD**.
You can also add Linux partitions from a newly installed disk straight into the current GRUB boot menu.
Or restore the bootloader for any other system that has lost GRUB unexpectedly.

**Manually pick the EFI partition, root `/`, separate `/boot` and `/home` partitions in the GUI**, then perform one of three operations:

1. **Reinstall the GRUB bootloader and rebuild the menu**: writes GRUB back to the ESP or the disk MBR, then rebuilds `grub.cfg`.
2. **Rebuild the GRUB menu only (fill in missing entries)**: does NOT run `grub-install` and does NOT overwrite EFI boot files or the MBR; regenerates `grub.cfg` from `/etc/grub.d` templates and uses `os-prober` to add Windows or other Linux entries to the GRUB menu.
3. **Append a single boot entry (leave existing GRUB untouched)**: runs neither `grub-install` nor a full `grub.cfg` regeneration; appends one `menuentry` pointing at the selected root partition to the chosen `grub.cfg`, backing up the original file first so existing menu lines stay byte-for-byte unchanged. Useful when GRUB already boots fine and you only want to add one more Linux entry.

The boot logic reuses the ESP detection, `bios_grub` fix and `grub-install` arguments proven in [`arch-mini`](https://github.com/mayloglog/arch-mini) (`calamares/scripts/calamares-final`).

- Runs as a regular user: elevates through a `pkexec` password prompt when a graphical session is available, otherwise via `sudo` — no manual `sudo` needed.
- The host can be a Live ISO or any installed Linux; `arch-chroot` is preferred, with automatic fallback to `chroot` plus bind mounts (no `arch-chroot` required on Ubuntu/Debian hosts).
- Adapts automatically to the **target system's** `/etc/os-release`: `grub-mkconfig` for Arch/Manjaro, `update-grub` for Ubuntu/Debian, `grub2-mkconfig -o /boot/grub2/grub.cfg` for Fedora/RHEL; missing-package hints, kernel/initrd naming and Secure Boot handling follow the target family.
- Can repair **the currently running system's own EFI/GRUB** or any other disk's target: selecting the local `/`, `/boot` or `/boot/efi` requires an explicit confirmation (or `--allow-running` / `--yes`), and in BIOS mode an extra confirmation is required if the target disk is the same disk as the running system.
- Does not touch mkinitcpio, user accounts, sudoers, networking or installed packages.
- `GRUB_DISABLE_OS_PROBER=false` is enabled only for the single `grub-mkconfig` run; `/etc/default/grub` is restored afterwards.

## Graphical interface

![Universal Boot Repair GUI (English)](docs/ui-en.png)

*English UI — UEFI/GRUB tabs and "Select EFI Partition" in the left header, BOOTICE-style boot-order toolbar, Backup / Restore, and the partition selection & repair form.*

- **Description and warnings**: the top of the form explains the tool's purpose, the risk of overwriting EFI/MBR, and reminds you to verify partition names with a disk utility (GParted, GNOME Disks, KDE Partition Manager) or `lsblk -f`.
- **Inline help**: descriptions for boot mode, operation, boot-entry location and the details button are shown directly in the form — no hovering or popup required.
- **One safe action button at the bottom**: **"Add repair (select EFI)"** always appends a single boot entry without touching existing GRUB or its menu. In UEFI mode an EFI partition must be selected first. The risky "Overwrite repair" button has been removed; reinstall/menu rebuild remain available only through the CLI `--action` option.
- **"Scan other systems" button**: runs `os-prober` on the host, lists detected Windows / other Linux installations in a dialog, and enables `os-prober` for the subsequent menu rebuild; shows an install hint if `os-prober` is missing.
- **Left EFI boot entries pane (BOOTICE-style, read-only)**: the main window is a self-drawn GTK3 panel (`lib/gtk-panel.py`, PyGObject) split into a permanent left list of boot entries on the detected EFI partition and the right repair form. The **"Inspect EFI boot entries"** button opens the same read-only inspector for any EFI partition (also the fallback when PyGObject is unavailable). Detected sources include Windows Boot Manager (with BCD menu titles), GRUB, Secure Boot shim, systemd-boot `loader/entries`, `grub.cfg` menu entries, `EFI/BOOT/BOOTX64.EFI` and matching `efibootmgr` NVRAM entries. Select an entry and click **Properties** to see its boot device, boot partition, GUID, boot file, system path and note. Nothing on the EFI partition is modified.
- **BOOTICE-style boot order toolbar** (native commands only): **UEFI / GRUB** toggle buttons sit in the header of the left pane (directly above the entry list) and switch between local UEFI firmware entries (ordered by BootOrder) and the host `grub.cfg` top-level menu entries, both managed by the same **↑ / ↓ / Default / Delete / Timeout / Update GRUB/EFI** toolbar. The compact toolbar sits at the bottom left, separated from the right-aligned repair buttons. **↑ / ↓ / Default / Delete / Timeout** stage changes first in either view: in UEFI view they reorder the firmware BootOrder, mark entries for deletion and set the firmware timeout; in GRUB view they reorder `grub.cfg` menu blocks, set the default entry, mark entries for deletion and set `GRUB_TIMEOUT`. **Delete** asks for confirmation and warns that staged deletions take effect only after clicking **Update GRUB/EFI**; clicking **Cancel** (in the dialog or the main window, or pressing Escape) restores them. **Update GRUB/EFI** commits staged EFI settings via `efibootmgr -b <num> -B` / `efibootmgr -o` / `efibootmgr -t`, rebuilds the host GRUB menu with `update-grub` / `grub2-mkconfig` / `grub-mkconfig`, and applies staged GRUB order/default/timeout/deletions to `/etc/default/grub` and `grub.cfg` (titles are used as stable identifiers, so reordering never leaves the default pointing at the wrong entry). Right-form selections stay intact across all toolbar actions and view switches. These actions affect the currently running machine only; non-UEFI systems or missing `efibootmgr` produce a clear error for the UEFI view. In the GRUB view, the **Hide GRUB menu** switch above the entry list controls `GRUB_TIMEOUT_STYLE` (`hidden` / `menu`); toggling it stages the change until **Update GRUB/EFI** is clicked (turning it off also ensures a non-zero timeout so the selection screen is visible). Similarly, a staged UEFI deletion is only written to NVRAM after clicking **Update GRUB/EFI** while in the UEFI view.
- **Cross-disk EFI partition picker & GRUB entry editor**: the **Select EFI Partition** button in the left header lets you choose any FAT/FAT32 EFI partition, including an ESP on another disk. The GRUB view then resolves that ESP's real `grub.cfg` (following Ubuntu/Debian/Fedora stub `search.fs_uuid` / `configfile` entries to the target root partition when needed) and the right form's EFI field is updated automatically. **Double-click a GRUB entry** to inspect and edit its title, `linux` line, `initrd` line and other menu statements; saving writes back to the selected target's `grub.cfg` with a `.ubr-bak` backup. Staged ↑ / ↓ / Default / Timeout and **Update GRUB/EFI** likewise apply to the chosen target without rebuilding the running system's GRUB menu. The host's `/etc/default/grub` and `grub.cfg` are never touched when editing another disk's ESP.
- **"Backup GRUB/EFI" / "Restore GRUB/EFI" buttons**: **Backup** opens a file-save dialog and writes a portable `.tar.gz` archive anywhere on disk containing the ESP's `EFI/` boot files, a raw `efibootmgr -v` / BootOrder / Timeout snapshot, and GRUB configuration files (`/etc/default/grub`, `grub.cfg`, `grubenv`, saved state). **Restore** opens a file-open dialog, shows the archive summary in a confirmation dialog, then writes files back after saving current versions as `.ubr-bak`, recreates missing `Boot####` NVRAM entries with `efibootmgr -c`, and reapplies `BootOrder` / `Timeout` via `efibootmgr -o` / `-t`. Restore does not call `update-grub`, so the restored `grub.cfg` is not overwritten. Both respect the EFI partition chosen with **Select EFI Partition** for files; the `efibootmgr` NVRAM part always applies to the running machine's firmware, since firmware NVRAM cannot belong to another disk.
- **"Rebuild EFI" button**: recovers lost Linux EFI boot loaders when firmware entries disappear (e.g. after an accidental ESP wipe). Defaults to a detected LiveCD / host EFI source (switchable to another EFI directory, backup, or installation ISO), copies the loader to the selected ESP's `EFI/<label>/` with SHA-256 verification, installs the removable `EFI/BOOT/BOOTX64.EFI` fallback (backing up any existing one), and recreates the NVRAM entry with `efibootmgr -c`. An optional Linux root path allows chroot reinstallation of GRUB. Existing ESP files are never deleted.
- **Guarded UEFI deletion**: when staged UEFI deletions exist, **Update GRUB/EFI** asks whether to also back up and remove the exact ESP boot files referenced by those NVRAM entries; the backup directory is chosen through a GTK folder picker outside the ESP (copied and SHA-256 verified before removal). This prevents firmware on some motherboards from re-scanning the ESP and recreating the deleted boot entry after reboot, while exact-path matching and a protection set for files still used by other NVRAM entries avoid harming other systems.
- **"View details" button**: opens a full explanation of the three operations, UEFI/BIOS details and warnings.
- **"Boot entry location"**: for `Add boot entry only`, choose whether to write to the host's `grub.cfg` (`/boot/grub/grub.cfg` on Arch/Debian, `/boot/grub2/grub.cfg` on Fedora/RHEL — lets you boot the other disk immediately) or the target system's `grub.cfg` (keeps the target's original menu).
- All GUI dialogs (main panel, details, scan results, EFI browser, GRUB entry editor, confirmations and file pickers) use a single GTK3 backend (`lib/gtk-panel.py` + `lib/gtk-dialogs.py`); no `yad` or `zenity` is required.

| Backend | When used | Experience |
|---|---|---|
| **GTK3** (GUI) | `DISPLAY` set, `python3` + `python3-gi` / `gir1.2-gtk-3.0` (`python-gobject` + `gtk3` on Arch/Fedora) | Self-drawn main window with left-pane header UEFI/GRUB tabs, BOOTICE-style toolbar, right repair form and GTK3 helper dialogs |
| **Terminal** | No `DISPLAY` or no PyGObject/GTK3 (SSH / headless) | Numbered lists and text prompts, zero GUI dependencies |

Packages install `os-prober`, `parted`, `grub` / `grub2-tools`, `python3-gi` / `gir1.2-gtk-3.0` (or `python-gobject` + `gtk3`) and other runtime dependencies automatically; when no GUI is available, the tool falls back to the terminal.

The GUI backend only collects choices — **the actual boot repair is done by `grub-install` / `grub2-install`, `grub-mkconfig` / `grub2-mkconfig` and `parted`**.

## Interface languages (i18n)

Ships with **English `en`**, **Simplified Chinese `zh_CN`** and **Traditional Chinese `zh_TW`**, selected automatically from the system locale:

- Detection order: `BOOT_REPAIR_LANG` > `LANGUAGE` > `LC_ALL` > `LC_MESSAGES` > `LANG` > `locale`
- `zh_CN / zh_SG / zh-Hans*` → Simplified Chinese; `zh_TW / zh_HK / zh_MO / zh-Hant*` → Traditional Chinese; everything else → English
- The detected language is passed through `sudo` / `pkexec` elevation and is not reset to English
- Override manually: `boot-repair --lang zh_TW` or `BOOT_REPAIR_LANG=en boot-repair`

Translations live in `lib/locale/`. To add a language, add `lib/locale/<lang>.sh` with the same keys and install it in `arch/PKGBUILD`, `debian/build-deb.sh` and `fedora/universal-boot-repair.spec`.

## One-command build and install

`./build.sh` detects the host distro and writes distributable packages to `dist/`:

```bash
cd universal-boot-repair
./build.sh            # Arch host: .pkg.tar.zst; Debian host: .deb; Fedora host: .rpm; plus portable .tar.zst
./build.sh --arch     # Arch/Manjaro .pkg.tar.zst only (makepkg)
./build.sh --deb      # Debian/Ubuntu .deb only (dpkg-deb, no root needed)
./build.sh --rpm      # Fedora/RHEL .rpm only (rpmbuild, requires rpm-build)
./build.sh --appimage # Offline-usable .AppImage (requires appimagetool at build time)
./build.sh --bundle   # Portable source .tar.zst only (includes install.sh, installs dependencies)
./build.sh --all      # Build all formats
```

| Artifact | Install command | Dependencies installed automatically |
|---|---|---|
| `dist/universal-boot-repair-0.2.0-1-any.pkg.tar.zst` | `sudo pacman -U dist/universal-boot-repair-0.2.0-1-any.pkg.tar.zst` | `bash util-linux parted os-prober grub python-gobject gtk3` |
| `dist/universal-boot-repair_0.2.0-1_all.deb` | `sudo apt install ./dist/universal-boot-repair_0.2.0-1_all.deb` | `bash util-linux parted os-prober grub-common grub2-common python3-gi gir1.2-gtk-3.0` |
| `dist/universal-boot-repair-0.2.0-1.fc*.noarch.rpm` | `sudo dnf install ./dist/universal-boot-repair-0.2.0-1.fc*.noarch.rpm` | `bash util-linux parted os-prober grub2-tools python3-gobject gtk3` (recommends `grub2-efi-x64`, `shim-x64`, `grub2-pc`, `dosfstools`, `gdisk`) |
| `dist/universal-boot-repair-0.2.0-1-any.tar.zst` | Extract and run `./install.sh` | Calls `pacman` / `apt-get` / `dnf` according to the host |
| `dist/universal-boot-repair-0.2.0-1-x86_64.AppImage` | `chmod +x` and run directly (no install, no network, no FUSE) | Self-extracting single-file image bundling this project's scripts/locales/adapters; the host still needs native `util-linux`, `parted`, `efibootmgr`, `grub*`, `python3-gi`/`gtk3` to act on real disks and firmware |

By default `./build.sh --appimage` produces a self-extracting image that does **not** need `libfuse.so.2` or `appimagetool`, so it runs directly on offline rescue systems. For a conventional AppImage built with `appimagetool`, use `./appimage/build-appimage.sh --standard` (place `appimagetool-x86_64.AppImage` in `appimage/` or set `APPIMAGETOOL`); that variant requires `libfuse.so.2` (`fuse2` on Arch, `libfuse2` on Debian/Ubuntu, `fuse-libs` on Fedora), or `APPIMAGE_EXTRACT_AND_RUN=1` / `./appimage/run-appimage.sh` on hosts without it.

After installation, open the desktop **application menu** and search for **"Boot Repair / 启动修复器"** (`/usr/share/applications/boot-repair.desktop`; clicking it prompts for elevation automatically). The CLI entry point is `/usr/bin/boot-repair`, shared libraries and locales are in `/usr/share/boot-repair/lib/`, platform adapters in `/usr/share/boot-repair/{arch,debian,fedora}/`, and documentation in `/usr/share/doc/universal-boot-repair/`.

## Usage

```bash
# Launch as a regular user (auto-elevation): pick partitions, mount, repair, unmount on exit
boot-repair

# Preview the plan only — no mounting, no writes
boot-repair --dry-run

# Advanced: partitions already mounted manually
mount /dev/nvme0n1p2 /mnt
mount /dev/nvme0n1p1 /mnt/boot/efi     # FAT32 ESP
boot-repair --root /mnt --mode uefi --action menu

# Append one boot entry to the host's GRUB menu (leave existing GRUB and menu untouched)
boot-repair --root /mnt --action add --grub-cfg host

# BIOS / Legacy
boot-repair --root /mnt --mode bios --disk /dev/sda

# Repair this machine's own EFI/GRUB (explicit opt-in; back up first)
boot-repair --root / --allow-running --action menu
```

Common options:

| Option | Description |
|---|---|
| `--root DIR` | Use an already mounted target root (skips the partition-picker UI) |
| `--esp / --boot / --home DEV` | Mount additional partitions together with `--root` |
| `--mode auto\|uefi\|bios` | Override the GUI boot mode; `auto` infers from the current Live boot |
| `--action install\|menu\|add` | `install` = reinstall bootloader + rebuild menu; `menu` = rebuild menu only; `add` = append one boot entry only |
| `--grub-cfg FILE` | `grub.cfg` to append to for `add`; `host` (default, auto-detects `/boot/grub2/grub.cfg` or `/boot/grub/grub.cfg`), `target`, or an absolute path |
| `--disk DEV` | Target disk for BIOS mode; inferred from the root partition if omitted |
| `--ui auto\|gtk\|cli` | Force the interactive backend (`yad`/`zenity` accepted as legacy aliases for `gtk`) |
| `--lang en\|zh_CN\|zh_TW` | Force the interface language (defaults to the system locale) |
| `--yes` | Skip confirmation prompts |
| `--allow-running` | Allow `--root /` to repair the running system's own EFI/GRUB without the extra warning prompt |
| `--dry-run` | Print the plan only |

## UEFI and BIOS details

- **UEFI**: probes `/boot/efi` and `/boot` with `findmnt -o FSTYPE` for a FAT32 ESP (also supports users who mount the ESP directly at `/boot`), runs `grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck` and verifies `EFI/BOOT/BOOTX64.EFI`. `--removable` ensures the disk still boots via the firmware's default path if NVRAM entries are lost or the disk is moved to another machine.
- **BIOS + GPT**: without a `bios_grub` partition, `grub-install` refuses to run because blocklists are unreliable. After user confirmation, the script uses `parted -m -s <disk> unit s print free` to find free space before the first partition, creates a 1–2 MiB partition with the `bios_grub` flag, then runs `grub-install --target=i386-pc --recheck <disk>`.
- **Mounting and cleanup**: mounts in the order `/` → `/boot` → `/boot/efi` → `/home` under `/mnt/boot-repair-target`, and unmounts in reverse on exit; if a selected partition is already mounted elsewhere by the Live system, it asks you to unmount it first to avoid conflicts.
- **Filling in missing entries**: clicking "Scan other systems" requires `os-prober` on the host; rebuilding the target menu also requires `os-prober` inside the target (Arch: `pacman -S os-prober`; Ubuntu/Debian: `apt install os-prober`; Fedora: `dnf install os-prober`) to detect Windows and other Linux systems. A warning is shown without aborting when it is missing.
- **Ubuntu / Debian**: menu rebuild prefers `update-grub` (from `grub2-common`) so `/etc/default/grub.d` snippets are handled correctly; under Secure Boot, UEFI mode tries to reuse the signed `shimx64.efi` from the ESP instead of writing an unsigned `BOOTX64.EFI` that firmware would reject.
- **Fedora / RHEL**: uses `grub2-install` / `grub2-mkconfig -o /boot/grub2/grub.cfg`, with `vmlinuz-*.x86_64` and `initramfs-*.img` (dracut naming). Fedora 34+ officially discourages `grub2-install` under UEFI because it overwrites pre-signed binaries, so UEFI mode copies the signed `EFI/fedora/shimx64.efi` + `grubx64.efi` from the ESP to `EFI/BOOT/BOOTX64.EFI`, recreating an ESP stub pointing to `/boot/grub2/grub.cfg` if needed. BIOS mode still uses `grub2-install --target=i386-pc`.
- **Append a single entry**: reads `vmlinuz-*` and the matching initramfs from the target `/boot`, generates `search` + `linux` + `initrd` entries from the root and `/boot` partition UUIDs, and backs up the original as `grub.cfg.boot-repair.bak.<timestamp>` before appending. Re-running for the same root UUID is detected and skipped. Note: a later `grub-mkconfig` on the host will overwrite entries appended directly to `grub.cfg`, so this operation must be repeated afterwards.

## Safety boundaries

- **Supported target families**: Arch / Manjaro, Ubuntu / Debian / Linux Mint, and Fedora / RHEL / CentOS / Rocky / AlmaLinux. LUKS unlocking, Btrfs subvolume auto-discovery, LVM, soft RAID, systemd-boot and Windows BCD repair are not supported.
- `install` overwrites `EFI/BOOT/BOOTX64.EFI` on the ESP or the target disk's MBR / BIOS Boot Partition; `menu` rebuilds `grub.cfg`; `add` only appends (with a backup first). All operations ask for confirmation before proceeding.
- Runs from any Linux environment. To repair **the local system**, run `boot-repair --root / --allow-running --action menu|install|add` (or confirm in the GUI); back up the ESP and GRUB config first because a failed repair can make this machine unbootable. To repair **another disk**, mount its root first and choose its partitions. In BIOS mode, an extra confirmation is shown if the target disk is the same as the running system's disk (overwriting the MBR can break the current boot).
- Verify partition names with a disk utility and back up important data before proceeding.

## Project layout

Shared code lives in the repository root and `lib/`; distro-specific code is in `arch/`, `debian/` and `fedora/`:

```
boot-repair.sh                    # Shared main program: argument parsing, auto-elevation, orchestration
boot-repair.desktop               # Shared desktop launcher (installed by all native packages)
lib/i18n.sh                       # Locale detection and message lookup
lib/locale/en.sh                  # English catalog (fallback)
lib/locale/zh_CN.sh               # Simplified Chinese catalog
lib/locale/zh_TW.sh               # Traditional Chinese catalog
lib/distro.sh                     # Target family detection, adapter loading and unified dispatch
lib/gtk-panel.py                  # Self-drawn GTK3 main window (PyGObject)
lib/gtk-dialogs.py                # Unified GTK3 helper dialogs (info/confirm/input/file/list/EFI browser/entry editor)
lib/ui-helper.sh                  # Shell wrapper around gtk-dialogs.py with CLI fallback
lib/partition-ui.sh               # Partition scan, GTK3/CLI selection, mount/unmount management
lib/ui-dialogs.sh                 # "Scan other systems" / "View details" / EFI boot-entry browser dialogs
lib/efi-scan.sh                   # Read-only EFI partition boot-entry scanner
lib/backup-restore.sh             # Portable GRUB/EFI backup & restore (tar.gz + native efibootmgr)
lib/efi-bootmgr.sh                # Native efibootmgr staged order/default/delete/timeout + commit
lib/efi-disable.sh                # Back up and remove ESP boot loaders for deleted entries
lib/efi-rebuild.sh                # Rebuild lost EFI boot loaders from an ISO or an existing EFI tree
lib/grub-menu.sh                  # GRUB menu lister, entry detail/editing, staged order/default/timeout and commit
lib/esp-target.sh                 # EFI partition picker and cross-disk GRUB config resolver
lib/esp-entry-edit.sh             # GRUB menuentry detail editor (GTK3 / CLI)
lib/grub-common.sh                # ESP probing, bios_grub fix, GRUB install, boot entry append
build.sh                          # One-command build entry point (detects host distro)
install.sh                        # Portable .tar.zst installer (auto-installs dependencies)
appimage/build-appimage.sh        # Offline-usable AppImage builder (AppDir + appimagetool)
arch/arch-distro.sh               # Arch/Manjaro adapter: pacman hints, kernel naming, grub-mkconfig
arch/PKGBUILD                     # Arch package metadata
debian/debian-distro.sh           # Debian/Ubuntu adapter: apt hints, kernel naming, update-grub, Secure Boot shim
debian/build-deb.sh               # Debian/Ubuntu .deb build script
debian/control / debian/postinst  # .deb metadata and desktop database refresh
fedora/fedora-distro.sh           # Fedora/RHEL adapter: dnf hints, grub2-*, /boot/grub2, signed shim reuse
fedora/universal-boot-repair.spec # RPM metadata and automatic dependencies
fedora/build-rpm.sh               # Fedora/RHEL .rpm build script
docs/USER-GUIDE.md                # English user guide (EFI, GRUB entries, Windows boot entry)
docs/USER-GUIDE.zh-CN.md          # Simplified Chinese user guide
docs/README.zh-CN.md              # Simplified Chinese documentation
docs/PITFALLS.zh-CN.md            # Local and test-machine troubleshooting notes
docs/ESP-CLEANUP.zh-CN.md         # Safe EFI System Partition cleanup guide (zh-CN)
docs/ui-en.png                    # English GUI screenshot shown in this README
README.md                         # This document
```

`lib/distro.sh` detects the target family from `/etc/os-release` and loads `arch/arch-distro.sh`, `debian/debian-distro.sh` or `fedora/fedora-distro.sh`; all three adapters are installed in every native package, so any host can repair a target of any supported family.

## Roadmap

- Verify on real UEFI and BIOS + GPT virtual machines, and document rollback on failure
- Make `add` also write `/etc/grub.d/55_boot-repair` so appended entries survive host kernel updates
- Evaluate a Windows-side BCD repair tool
- Evaluate Btrfs subvolume auto-mounting and systemd-boot on demand

## Related documentation

- [User Guide](docs/USER-GUIDE.md) (EFI setup, manual GRUB entries, adding a Windows boot entry from Linux)
- [用户指南](docs/USER-GUIDE.zh-CN.md) (简体中文用户指南)
- [简体中文说明](docs/README.zh-CN.md) (Simplified Chinese README)
- [本机与测试机踩坑记录](docs/PITFALLS.zh-CN.md) (Troubleshooting notes, zh-CN)
- [EFI 分区占满清理方法](docs/ESP-CLEANUP.zh-CN.md) (Safe ESP cleanup, zh-CN)
