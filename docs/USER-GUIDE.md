# User Guide

> [English](USER-GUIDE.md) | [简体中文](USER-GUIDE.zh-CN.md) | [Main README](../README.md) | [Troubleshooting notes (zh-CN)](PITFALLS.zh-CN.md)

This guide takes you from "I have a disk with Linux/Windows on it" to being able to configure EFI boot settings, edit GRUB entries by hand, and add a Windows boot entry from scratch under Linux. It assumes the English UI shown in the [main README](../README.md); all button names below match that screenshot.

> **Status notice:** The UI and workflow are in place, but this project still needs extensive real-hardware testing. Always make a backup before clicking anything that writes to an EFI partition, NVRAM or `grub.cfg`.

---

## 0. Before you start

### Know the two sides

| Term | Meaning |
|---|---|
| **Host / running system** | The Linux you booted right now (Live ISO or installed Linux). `efibootmgr` and the `UEFI` tab always manage **this machine's firmware NVRAM**. |
| **Target** | Another disk / partition whose boot loader you want to configure. The `GRUB` tab and **Select EFI Partition** can point at that target's ESP without touching the host's `/etc/default/grub` or `/boot/grub/grub.cfg`. |

### Three commands you should run first

```bash
lsblk -f                       # find EFI partitions (FSTYPE vfat), root, /boot, Windows partition
sudo efibootmgr -v             # current UEFI firmware entries, BootOrder, Timeout
sudo findmnt -T /boot/efi      # where the running system's ESP is mounted
```

An **ESP (EFI System Partition)** is a FAT32 partition, usually 100–512 MiB, flagged `boot, esp`. Typical contents:

- Linux: `EFI/ubuntu/shimx64.efi`, `EFI/grub/grubx64.efi`, `EFI/BOOT/BOOTX64.EFI`
- Windows: `EFI/Microsoft/Boot/bootmgfw.efi` and `EFI/Microsoft/Boot/BCD`

### Safety rules

1. **Click `Backup GRUB/EFI` first** and save the `.tar.gz` somewhere outside the ESP (e.g. `/home` or a USB stick). It captures the ESP's `EFI/` files, `efibootmgr -v`, BootOrder/Timeout and GRUB config files.
2. The right-hand repair form can also target the running system's `/`, `/boot` or `/boot/efi` to repair the local boot loader, but it shows an explicit warning and asks for confirmation; for CLI repair use `boot-repair --root / --allow-running --action menu|install|add`.
3. `UEFI` tab actions (order, default, timeout, delete) call native `efibootmgr` on the **running machine** only. `GRUB` tab actions apply to the ESP selected with **Select EFI Partition**.
4. Every staged change is reversible until you click **`Update GRUB/EFI`**. Clicking **`Cancel`**, closing the window or pressing **Esc** discards all staged changes.

### Launch

```bash
boot-repair                      # regular user; auto-elevates via pkexec / sudo
BOOT_REPAIR_LANG=en boot-repair  # force English (or: boot-repair --lang en)
```

If PyGObject/GTK3 is present you get the self-drawn GTK3 panel (the screenshot in the README) and all helper dialogs use GTK3 as well. Without a display or PyGObject/GTK3 the tool falls back to a plain terminal UI; the underlying commands are the same.

---

## 1. The English UI at a glance

```
┌───────────────────────────────┬──────────────────────────────────────────────┐
│ UEFI  GRUB   Select EFI Partition │ WHAT IT DOES / WARNING ...                   │
│ Boot entry                        │ EFI INSPECTOR & BOOT ORDER ...               │
│ Boot0004 · Ubuntu · default       │ Root partition /          [ None        ▾ ] │
│ Boot0000 · Windows Boot Manager   │ EFI partition FAT32       [ None        ▾ ] │
│ ...                               │ Separate /boot ...        [ None        ▾ ] │
│                                   │ Boot mode                 [ Auto        ▾ ] │
│                                   │ Action                    [ Reinstall...▾ ] │
│                                   │ Where to add the entry    [ Current...  ▾ ] │
├───────────────────────────────┼──────────────────────────────────────────────┤
│ ↑  ↓  Default  Delete  Timeout  Update GRUB/EFI │ Backup GRUB/EFI  Restore GRUB/EFI │ Cancel  Add repair (select EFI) │
└───────────────────────────────┴──────────────────────────────────────────────┘
```

| Area | What it does |
|---|---|
| `UEFI` / `GRUB` tabs (top left) | Switch the boot-entry list between this machine's firmware `Boot####` entries (sorted by `BootOrder`) and the top-level `menuentry` / `submenu` blocks of the selected ESP's `grub.cfg`. |
| `Select EFI Partition` | Choose any FAT/FAT32 ESP, **including one on another disk**. The right-hand `EFI partition FAT32` field follows automatically. For Ubuntu/Debian/Fedora ESPs that only contain a `search.fs_uuid` + `configfile` stub, the tool follows the stub to the target root's real `grub.cfg`. |
| Entry list | Click to select. In `GRUB` view, **double-click** an entry to open the entry editor. |
| `↑` / `↓` / `Default` / `Delete` / `Timeout` | **Stage** changes in the active view (see §2). |
| `Update GRUB/EFI` | **Commit** all staged changes with native commands; this is the only step that writes. |
| `Backup GRUB/EFI` / `Restore GRUB/EFI` | File save / file open dialogs for a portable `.tar.gz` snapshot (see §5). |
| `Cancel` / `Add repair (select EFI)` | Leave without writing / append one Linux boot entry to the chosen `grub.cfg`. The high-risk "Overwrite repair" button has been removed; `install` and `menu` actions are CLI-only (`--action install|menu`). |

---

## 2. Task 1 — Setting up EFI (order, default, timeout, deleting entries)

This is the BOOTICE-like part of the tool. **Everything is staged first** so you can inspect the result and back out.

### 2.1 Choose the target ESP

1. Click **`Select EFI Partition`**.
2. Pick the ESP (for example `/dev/nvme0n1p1 · 428M · vfat · /dev/nvme0n1`), or choose **Reset to local ESP** to return to the running system's ESP.
3. Confirm the `EFI partition FAT32` dropdown on the right now shows the same device.

### 2.2 Set the default OS and boot order

**UEFI tab** (changes this machine's firmware NVRAM):

1. Click `UEFI`. The first entry is the current `BootOrder` default and is tagged `· default`.
2. Select the entry you want, then click **`Default`** (moves it to the front of `BootOrder`), or use **`↑` / `↓`** to fine-tune its position.
3. Optional: click **`Timeout`** and enter the firmware menu timeout in seconds.
4. Click **`Update GRUB/EFI`** to commit. Equivalent native command:
   ```bash
   sudo efibootmgr -o 0000,0004,0005     # BootOrder
   sudo efibootmgr -t 5                  # Timeout in seconds
   ```

**GRUB tab** (changes the selected ESP's GRUB menu):

1. Click `GRUB`. The list shows the top-level entries in the resolved `grub.cfg`; `· default` marks the current default.
2. Select an entry and click **`Default`**, or reorder with **`↑` / `↓`**.
3. Optional: click **`Timeout`** to set `GRUB_TIMEOUT`.
4. Click **`Update GRUB/EFI`**. The tool rebuilds the host menu with `update-grub` / `grub-mkconfig` / `grub2-mkconfig`, reorders the top-level `menuentry` / `submenu` blocks, and writes `GRUB_DEFAULT` / `GRUB_TIMEOUT` (or `set default="N"` / `set timeout=N` directly into a target `grub.cfg` when editing another disk's ESP). Titles are used as stable identifiers, so the default never points at the wrong entry after reordering.

### 2.3 Delete a boot entry safely

1. Select an entry and click **`Delete`**.
2. A confirmation dialog appears: *"Delete '<entry>'? This takes effect only after clicking 'Update GRUB/EFI'; click Cancel to restore."*
3. Clicking **OK** only **marks** it: the entry moves to the end of the list with strikethrough and a `pending delete` tag.
4. To undo: click the same marked entry and **`Delete`** again (toggle), or click **`Cancel`** in the dialog / main window (or press **Esc**) to discard *all* staged changes.
5. Clicking **`Update GRUB/EFI`** removes it for real:
   - UEFI: `sudo efibootmgr -b 0003 -B`, then `efibootmgr -o <remaining order>` (the tool refuses to delete the last remaining entry).
   - GRUB: the `menuentry` / `submenu` block is removed from `grub.cfg`, `set default="N"` / `GRUB_DEFAULT` is recalculated, and the deleted title is remembered so a later `update-grub` does not resurrect an os-prober entry.

### 2.4 Inspect an EFI entry without changing anything

Select an entry in the `UEFI` list to see the firmware device path, GUID and boot file. `Boot entry` / **Inspect EFI boot entries** lets you browse EFI files (Windows Boot Manager with BCD titles, GRUB, shim, systemd-boot `loader/entries`, `EFI/BOOT/BOOTX64.EFI`) read-only for any ESP.

---

## 3. Task 2 — Manually adding / editing a GRUB entry

There are three ways, depending on whether you want to edit an existing entry, add a Linux entry quickly, or create a permanent custom entry.

### 3.1 Edit an existing GRUB entry in the GUI (fastest)

1. Click **`Select EFI Partition`** and choose the ESP of the disk you want to edit.
2. Switch to the **`GRUB`** tab. If the ESP only holds a stub, the real target `grub.cfg` is resolved automatically.
3. **Double-click** an entry. The detail editor shows four fields:
   - **Name** — the title inside `menuentry '...'`
   - **Linux line** — the `linux ...` arguments (kernel path + `root=UUID=...` + extra kernel parameters)
   - **Initrd line** — the `initrd ...` path
   - **Other statements** — everything else in the block (`search`, `insmod`, `chainloader`, `set root`, `echo`, ...), one statement per line
4. Edit what you need and click **OK**. The tool writes the block back to the target `grub.cfg` and saves the previous version as `grub.cfg.ubr-bak`.

Example of a Linux entry with a separate `/boot`:

```
Name:        My Arch (UUID 3f2a...)
Linux line:  /boot/vmlinuz-linux rw root=UUID=3f2a... initrd=\intel-ucode.img
Initrd line: /boot/initramfs-linux.img
Other statements:
    insmod part_gpt
    insmod ext2
    search --no-floppy --fs-uuid --set=root 1b7c-9e21
```

Leave **Linux line** and **Initrd line** empty for a chainload entry and put `search` + `chainloader` in **Other statements** (see §4.2).

### 3.2 Append one Linux boot entry without touching the existing menu

Use this when GRUB already boots fine and you only need one more Linux entry:

- **GUI**: select the root / EFI / `/boot` partitions on the right, choose `Action` → *Add boot entry only*, choose `Where to add the entry` (`Current system` = host `grub.cfg` so you can boot the other disk immediately; `Target system` = mounted system's `grub.cfg`), then click **`Add repair (select EFI)`**.
- **CLI**:
  ```bash
  sudo boot-repair --root /mnt --action add --grub-cfg host
  ```

The tool reads `vmlinuz-*` and the matching initramfs from the target `/boot`, generates `search` / `linux` / `initrd` lines from the root and `/boot` UUIDs, backs up `grub.cfg` to `grub.cfg.boot-repair.bak.<timestamp>` before appending, and skips duplicates for the same root UUID.

### 3.3 Create a permanent custom GRUB entry (survives `update-grub`)

Direct edits to `grub.cfg` are overwritten the next time `update-grub` / `grub-mkconfig` runs. For a lasting entry, add a script on the system that owns GRUB:

```bash
sudo tee /etc/grub.d/40_custom <<'EOF'
#!/bin/sh
exec tail -n +3 "$0"
menuentry 'My custom Linux' {
    insmod part_gpt
    insmod ext2
    search --no-floppy --fs-uuid --set=root <ROOT-UUID>
    linux   /vmlinuz-linux rw root=UUID=<ROOT-UUID> quiet
    initrd  /initramfs-linux.img
}
EOF
sudo chmod +x /etc/grub.d/40_custom
sudo update-grub              # Ubuntu/Debian
# sudo grub-mkconfig -o /boot/grub/grub.cfg     # Arch/Manjaro
# sudo grub2-mkconfig -o /boot/grub2/grub.cfg   # Fedora/RHEL
```

Then use the tool's **`GRUB`** tab + **`Default`** + **`Update GRUB/EFI`** to make that entry the default.

---

## 4. Task 3 — Adding a Windows boot entry from scratch under Linux

First confirm Windows is still present and find its ESP:

```bash
lsblk -f                                  # look for the FAT32 ESP on the Windows disk
sudo mount /dev/nvme0n1p1 /mnt/win-esp     # example: Windows ESP
ls /mnt/win-esp/EFI/Microsoft/Boot/        # bootmgfw.efi and BCD must exist
sudo umount /mnt/win-esp
ESP_UUID=$(blkid -s UUID -o value /dev/nvme0n1p1); echo "$ESP_UUID"
ESP_PARTUUID=$(blkid -s PARTUUID -o value /dev/nvme0n1p1); echo "$ESP_PARTUUID"
```

> This tool does **not** repair Windows BCD. If `EFI/Microsoft/Boot/bootmgfw.efi` or the BCD store is missing/corrupt, repair Windows first (Windows installation media → *Startup Repair* / `bcdboot C:\Windows /s S: /f UEFI`).

Pick one of the three methods below. **Method A** is the cleanest when Windows is UEFI-installed; **Method B** puts Windows inside the Linux GRUB menu; **Method C** is the automatic route.

### Method A — Native UEFI firmware entry (recommended, independent of GRUB)

Create the `Boot####` NVRAM entry directly with `efibootmgr`, then manage it with the tool's `UEFI` tab:

```bash
sudo efibootmgr -c \
  -d /dev/nvme0n1 -p 1 \
  -L "Windows Boot Manager" \
  -l '\EFI\Microsoft\Boot\bootmgfw.efi'
sudo efibootmgr -v | grep -i "Windows"
```

- `-d` is the **whole disk**, `-p` is the **ESP partition number**, `-l` uses **backslashes** and a leading `\` for UEFI paths.
- Now open `boot-repair`, click the **`UEFI`** tab, select *Windows Boot Manager*, click **`Default`** (or `↑` / `↓`), optionally **`Timeout`**, then **`Update GRUB/EFI`**.
- To boot Windows just once without changing the default, use your firmware boot menu (usually `F11` / `F12` / `Esc`).

### Method B — GRUB chainload entry (Windows appears in the Linux GRUB menu)

**B1. Permanent way (recommended for GRUB menus)** — add to the Linux system that owns GRUB (`/etc/grub.d/40_custom`):

```bash
sudo tee -a /etc/grub.d/40_custom <<'EOF'
menuentry 'Windows Boot Manager (chainload)' {
    insmod part_gpt
    insmod fat
    search --no-floppy --fs-uuid --set=root <ESP-UUID>
    chainloader /EFI/Microsoft/Boot/bootmgfw.efi
}
EOF
sudo chmod +x /etc/grub.d/40_custom
sudo update-grub              # or grub-mkconfig -o /boot/grub/grub.cfg
```

Substituting `<ESP-UUID>` with the UUID printed above. `search.fs_uuid <ESP-UUID> root` also works in `grub.cfg` (the `search --fs-uuid --set=root` form is the canonical GRUB syntax).

**B2. GUI way with this tool** — if you already have a spare/duplicate `menuentry` in the target `grub.cfg`:

1. Click **`Select EFI Partition`** → choose the Linux disk's ESP, switch to **`GRUB`**.
2. **Double-click** the entry you want to turn into a Windows launcher.
3. Set **Name** to `Windows Boot Manager`, clear **Linux line** and **Initrd line**, and set **Other statements** to:
   ```
   insmod part_gpt
   insmod fat
   search --no-floppy --fs-uuid --set=root <ESP-UUID>
   chainloader /EFI/Microsoft/Boot/bootmgfw.efi
   ```
4. Click **OK** (a `.ubr-bak` backup is created), then use **`Default`** and **`Update GRUB/EFI`** if you want Windows to boot first.

> Do not convert your only Linux entry this way — you would lose the ability to boot Linux from that menu entry. Prefer B1 or make a copy of the block first.

### Method C — Automatic detection with `os-prober`

1. Click **`Scan other systems`** in the right-hand form. If `os-prober` is missing, install it on the host (`pacman -S os-prober` / `apt install os-prober` / `dnf install os-prober`).
2. Confirm Windows appears in the scan result.
3. Rebuild the target menu: `boot-repair --root /mnt --action menu` (or `grub-mkconfig` / `update-grub` inside the target). `GRUB_DISABLE_OS_PROBER=false` is enabled only for that run and restored afterwards.
4. Back in the GUI `GRUB` tab, select *Windows Boot Manager*, click **`Default`** and **`Update GRUB/EFI`**.

### Windows-specific checks before rebooting

- **BitLocker**: if Windows uses BitLocker, have the recovery key ready — changing firmware NVRAM or Secure Boot state can trigger a recovery prompt.
- **Secure Boot**: `chainloader /EFI/Microsoft/Boot/bootmgfw.efi` works with Secure Boot as long as the Windows bootloader is intact and signed. Do not replace `bootmgfw.efi` with an unsigned binary.
- **Fast Startup / hibernation**: if Windows does not boot or shows a disk error after a chainload, disable Windows Fast Startup and clear hibernation (`powercfg /h off` from an elevated Windows prompt).
- **Different disks**: when Linux and Windows live on separate disks, keep each OS's `Boot####` entry pointing at its own ESP (`-d` / `-p` in `efibootmgr`, `search --fs-uuid` in GRUB) so replacing one disk does not break the other.
- Verify before rebooting:
  ```bash
  sudo efibootmgr -v | grep -i "Windows"
  grep -i "windows" /boot/grub/grub.cfg     # if using Method B/C
  ```

---

## 5. Backup, restore and rollback

| Action | Steps |
|---|---|
| **Back up** | Click **`Backup GRUB/EFI`** → choose a path outside the ESP (e.g. `/home/you/boot-backup.tar.gz`) → Save. The archive contains `manifest`, `efi-nvram.txt`, `efi-info.txt`, `efi-files/EFI/` and `grub-files/`. |
| **Restore** | Click **`Restore GRUB/EFI`** → select the archive → review the summary (creation time, target ESP, firmware entry count, GRUB file count, BootOrder/Timeout) → confirm. Current files are saved as `.ubr-bak` first; missing `Boot####` firmware entries are recreated with `efibootmgr -c`, and `BootOrder` / `Timeout` are reapplied with `efibootmgr -o` / `-t`. `update-grub` is **not** called, so the restored `grub.cfg` is preserved. |
| **Undo a staged edit** | Click **`Cancel`** / close the window / press **Esc**, or re-click a `pending delete` entry; files on disk and NVRAM are unchanged until **`Update GRUB/EFI`**. |
| **Manual rollback** | Copy back the `.ubr-bak` / `grub.cfg.boot-repair.bak.<timestamp>` files, or restore from a Live ISO: `sudo mount /dev/<linux-root> /mnt && sudo mount /dev/<esp> /mnt/boot/efi && sudo arch-chroot /mnt` then rerun the distro's `grub-install` + `grub-mkconfig` / `update-grub` / `grub2-mkconfig`. |

---

## 6. Quick reference

```bash
# Inspect
lsblk -f
sudo efibootmgr -v
BOOT_REPAIR_LANG=en boot-repair

# Firmware default / timeout (also done by the UEFI tab + Update GRUB/EFI)
sudo efibootmgr -o 0000,0004
sudo efibootmgr -t 5

# Add a native Windows UEFI entry
sudo efibootmgr -c -d /dev/nvme0n1 -p 1 -L "Windows Boot Manager" \
  -l '\EFI\Microsoft\Boot\bootmgfw.efi'

# CLI equivalents of the right-hand form
boot-repair --dry-run
boot-repair --root /mnt --action add --grub-cfg host
boot-repair --root /mnt --action menu
boot-repair --root /mnt --mode bios --disk /dev/sda
```

## 7. Known limits

- LUKS unlocking, Btrfs subvolume auto-discovery, LVM, soft RAID, systemd-boot and **Windows BCD repair** are not implemented.
- Editing another disk's `grub.cfg` does not change that machine's firmware NVRAM (NVRAM belongs to the machine you are currently running on).
- A future `update-grub` / `grub-mkconfig` on the host overwrites entries appended directly to `grub.cfg`; put long-term custom entries in `/etc/grub.d/40_custom`.
- **Only the UI and its staging/commit workflow are considered complete so far; extensive testing on real UEFI and BIOS + GPT machines is still required.**
