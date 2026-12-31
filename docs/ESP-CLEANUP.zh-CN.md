# EFI 系统分区（ESP）占满时的安全清理方法

本文记录 ESP（常见挂载点 `/boot` 或 `/boot/efi`，多为 100–300 MB 的 FAT32 分区）被占满时的排查与清理流程，并附上 `universal-boot-repair` 测试机的真实清理记录。所有路径与设备名请按实际环境替换。

> **首要原则**：先备份、再校验、后删除；不按哈希或目录名猜测删除别的系统的引导文件；不删除当前 GRUB 菜单正在引用的内核与 initramfs。

---

## 1. 确认症状与 ESP 位置

```bash
df -h /boot /boot/efi
findmnt -no TARGET,SOURCE,FSTYPE,SIZE,USED,AVAIL | grep -iE 'vfat|/boot'
```

UEFI 系统常见两种情况：

| 挂载方式 | `df` 目标 | 特点 |
|---|---|---|
| ESP 挂 `/boot`（Arch/Manjaro 常见） | `/boot` | 内核、initramfs 与 `EFI/` 共用同一分区，最容易被撑满 |
| ESP 挂 `/boot/efi`（Ubuntu/Debian/Fedora 常见） | `/boot/efi` | 内核在根分区，ESP 只放引导器，通常较宽裕 |

查看占用排行与 NVRAM 实际引用：

```bash
sudo du -ah /boot | sort -rh | head -40
sudo find /boot -type f -printf '%s\t%p\n' | sort -rn | head -30
sudo efibootmgr -v | grep -E 'BootOrder|Boot[0-9]{4}'
```

`efibootmgr -v` 中 `HD(...,GPT,<PARTUUID>,...)/\EFI\...` 才是固件真正加载的文件；其它目录未必被 NVRAM 引用，但也可能是 `EFI/BOOT/BOOTX64.EFI` 这类通用回退引导，删除前仍需确认。

## 2. 先做可还原备份

在**非 ESP** 的分区（如用户家目录）建立备份目录，逐文件复制并比对 SHA-256：

```bash
BK="$HOME/esp-cleanup-backup-$(date +%Y%m%d-%H%M%S)"
sudo mkdir -p "$BK/EFI/linux" "$BK/EFI/Boot" "$BK/grub"
sudo cp -a /boot/EFI/linux/BOOTX64.EFI "$BK/EFI/linux/"
sudo cp -a /boot/initramfs-7.3-x86_64.img "$BK/"
sudo sha256sum /boot/EFI/linux/BOOTX64.EFI "$BK/EFI/linux/BOOTX64.EFI" \
               /boot/initramfs-7.3-x86_64.img "$BK/initramfs-7.3-x86_64.img"
```

只有成对哈希一致，才执行后续删除。FAT32 → ext4 会丢失 FAT 权限属性，但引导文件内容一致，需要还原时直接 `cp -a` 回原路径即可。

## 3. 可以清理的内容

| 类别 | 典型路径 | 判断依据 | 风险 |
|---|---|---|---|
| 误装的 ISO / LiveCD 引导 | `/boot/EFI/linux/BOOTX64.EFI` | 来源为安装 ISO 的 `EFI/BOOT`，通常十几 MB；`efibootmgr -v` 无对应 NVRAM 项 | 低（确认目标系统用 `EFI/<vendor>/` 启动） |
| 重复的 initramfs | `/boot/initramfs-<ver>-x86_64.img` 与 `/boot/initramfs-linux.img` | `sha256sum` 完全一致，且 `grub.cfg` 只引用其中一个 | 低（删除未被 `grub.cfg` 引用的那份；注意下次 `mkinitcpio -P` 可能再生成） |
| 工具备份残留 | `*.ubr-bak`、`*.ubr-bak-<时间戳>` | 与当前文件大小、哈希一致或为 0 字节 | 低 |
| 禁用后遗留的空目录 | `/boot/EFI/UBR_DISABLED_*` | `find ... -type f` 为空 | 低 |
| 旧内核与旧 initramfs | `/boot/vmlinuz-<旧版本>`、`/boot/initramfs-<旧版本>` | 当前 `grub.cfg` 的高级选项不再需要时可删 | 中（保留至少一个可启动内核） |
| GRUB 主题/语言包/字体 | `/boot/grub/themes/`、`/boot/grub/locale/`、`/boot/grub/fonts/` | 极端空间不足时按 `du` 结果精简 | 中（会失去主题或本地化显示） |

**不要碰**：`EFI/Microsoft/`（Windows 引导，含字体与语言包，常占 30 MB 以上）、`EFI/<当前系统>/`、`EFI/Boot/BOOTX64.EFI`（通用回退引导）、`grub/grub.cfg` 与 `grub/x86_64-efi/` 模块、当前 `grub.cfg` 的 `linux` / `initrd` 行指向的文件。

检查当前 GRUB 引用的内核与 initramfs：

```bash
grep -E '^\s*(linux|initrd)\s' /boot/grub/grub.cfg
```

## 4. 实测清理记录（测试机 Manjaro，ESP 100 MB）

清理前 `/dev/nvme0n1p1` 挂 `/boot`，**100M 已用、仅剩 2K**。占用构成：

- `/boot/EFI/linux/BOOTX64.EFI`：16,191,488 字节（之前从 Ventoy ISO 重建 EFI 时误装，NVRAM 无引用）
- `/boot/initramfs-7.3-x86_64.img`：10,637,984 字节（与 `/boot/initramfs-linux.img` SHA-256 完全相同，而 `grub.cfg` 使用的是 `initramfs-linux.img`）
- `/boot/EFI/Boot/BOOTX64.EFI.ubr-bak-20261231-221616`：0 字节
- `/boot/grub/grub.cfg.ubr-bak`：4,767 字节（与 `grub.cfg` 相同）
- `/boot/EFI/UBR_DISABLED_UBUNTU/`：空目录

先将上述文件备份并校验到 `$HOME/esp-cleanup-backup-<时间戳>/`，再执行：

```bash
sudo rm -f /boot/EFI/linux/BOOTX64.EFI
sudo rmdir /boot/EFI/linux
sudo rm -f /boot/EFI/Boot/BOOTX64.EFI.ubr-bak-20261231-221616
sudo rm -f /boot/initramfs-7.3-x86_64.img
sudo rm -f /boot/grub/grub.cfg.ubr-bak
sudo find /boot/EFI/UBR_DISABLED_UBUNTU -depth -type d -empty -delete
sync
```

清理后：**74M 已用、26M 可用**；`EFI/arch-mini/grubx64.efi`、`EFI/Boot/BOOTX64.EFI`、`EFI/Microsoft/`、内核与 initramfs 完好，`BootOrder: 0000,0006,0002`（`arch-mini`、`Windows Boot Manager`、`Hard Drive`）未变，系统正常启动。

## 5. 根治建议

1. **扩容 ESP 至 300–512 MB**：双系统或 ESP 挂 `/boot` 时，100 MB 极易被多份内核 + initramfs + Windows/GRUB 引导撑满；用 GParted 在相邻空闲空间调整 ESP 大小（需备份重要数据）。
2. **避免重复 initramfs**：检查 `/etc/mkinitcpio.d/*.preset`，让多个 preset 指向同一 `default_image`，或只保留一个 preset。
3. **重建 EFI 时不要重复塞入 ISO 引导**：本工具 0.2.0 的「重建 EFI」默认选用 LiveCD / 宿主 EFI 来源且只增不删；若之前误选 ISO 导致 `EFI/linux/` 占 16 MB，可按第 3 节清理。
4. **删除 UEFI 启动项时使用备份目录选择**：`universal-boot-repair` 在删除 NVRAM 项时可将对应 ESP 引导文件备份到 ESP 之外的目录，避免固件重启后重建，同时不会占满 ESP（详见 [踩坑记录](PITFALLS.zh-CN.md) 第九节）。
