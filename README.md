# arch-mini-boot-repair

> **草稿（DRAFT）**：从 arch-mini Live ISO 为「已经装好的 Arch / Manjaro 系统」重新安装 GRUB 引导的辅助工具。尚未实机验证，接口与行为可能在后续改动。

## 它做什么

只做一件事：**给已有系统重写引导并重建 `grub.cfg`**。

- 不修改 `/etc/default/grub`、mkinitcpio、用户权限、sudoers、网络或已安装包
- 不调用 Calamares，不重新解包 rootfs
- 引导逻辑直接复用 [arch-mini](https://github.com/mayloglog/arch-mini) 中 `calamares/scripts/calamares-final` 已验证过的 ESP 探测、`bios_grub` 补齐与 `grub-install` 参数

## 与 zenity 的关系

zenity **不是**写引导的工具，只负责图形对话框（选模式、选目标磁盘、确认、报错）。真正的写入由 `grub-install`、`grub-mkconfig`、`parted` 完成。

脚本启动时检测 `DISPLAY` 与 `zenity`：可用则显示 GTK 对话框，否则自动降级为终端交互（适合 SSH 排障）。Live 环境默认未装 zenity，如需 GUI 可手动 `pacman -S zenity`。

## 用法

从 arch-mini Live ISO 启动，先手动挂载目标系统（本工具不负责解锁/发现复杂存储布局）：

```bash
# UEFI 示例
mount /dev/nvme0n1p2 /mnt
mount /dev/nvme0n1p1 /mnt/boot/efi     # FAT32 ESP

boot-repair.sh --root /mnt --mode uefi

# BIOS / Legacy 示例
mount /dev/sda2 /mnt
boot-repair.sh --root /mnt --mode bios --disk /dev/sda
```

常用参数：

| 参数 | 说明 |
|---|---|
| `--root DIR` | 目标系统 `/` 的挂载点，默认 `/mnt` |
| `--mode uefi\|bios\|auto` | 引导模式，`auto` 按当前 Live 启动方式推断 |
| `--disk DEV` | BIOS 模式的目标磁盘；省略时由根分区推导或交互选择 |
| `--yes` | 跳过确认框 |
| `--dry-run` | 只打印计划，不写入任何内容 |
| `-h, --help` | 显示帮助 |

## UEFI 与 BIOS 的处理细节

- **UEFI**：用 `findmnt -o FSTYPE` 在 `/boot/efi` 和 `/boot` 探测 FAT32 ESP（兼容用户把 ESP 直接挂到 `/boot` 的习惯），执行 `grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck`，并校验 `EFI/BOOT/BOOTX64.EFI` 存在。`--removable` 让系统在 NVRAM 启动项丢失或换机后仍可从固件默认路径启动。
- **BIOS + GPT**：若缺 `bios_grub` 分区，`grub-install` 会因 blocklists 不可靠而拒绝执行。脚本在用户确认后，用 `parted -m -s <disk> unit s print free` 找首分区前的空闲区创建 1–2 MiB 分区并打上 `bios_grub` 标记，再执行 `grub-install --target=i386-pc --recheck <disk>`。
- 最后在 chroot 内执行 `grub-mkconfig -o /boot/grub/grub.cfg`。

## 安全边界（首版）

- **不支持** LUKS 解锁、Btrfs 子卷自动发现、LVM、软 RAID、systemd-boot、Windows BCD 修复；这类布局请先手动挂载根分区与 ESP 到 `--root` 下再运行。
- 会覆盖目标 ESP 的 `EFI/BOOT/BOOTX64.EFI` 或目标磁盘的 MBR / BIOS Boot Partition，执行前均有确认提示。
- 仅建议在 arch-mini Live ISO 中运行；请勿对当前正在运行的系统盘执行。

## 文件结构

```
boot-repair.sh          # 主程序：参数解析、GUI/CLI 交互、流程编排
lib/grub-common.sh      # ESP 探测、bios_grub 补齐、grub-install 封装
README.md
```

## 后续计划

- 在真实 UEFI 与 BIOS + GPT 虚拟机上验证，并补充失败回滚说明
- 增加桌面启动器（`.desktop`），方便 Live 桌面用户直接点开
- 视需求评估是否支持 Btrfs 子卷自动挂载与 systemd-boot
