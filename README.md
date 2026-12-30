# universal-boot-repair

> **通用启动修复器（草稿 DRAFT）**：先从 Arch / Manjaro 端做起，后续再扩展到其他发行版与平台。可从任意 Linux 环境（Live ISO 或已安装系统）运行，尚未实机验证，接口与行为可能在后续改动。

## 它做什么

在本机挂载另一块硬盘上的 Linux 系统后，**通过图形界面手动选择 EFI 分区、根分区 `/`、独立 `/boot` 与 `/home` 分区**，一键完成以下两种操作之一：

1. **重装 GRUB 引导器并重建菜单**：把 GRUB 写回 ESP 或磁盘 MBR，再重建 `grub.cfg`
2. **仅重建 GRUB 菜单（补齐引导项）**：不覆盖已装好的 EFI 引导文件，只重建 `grub.cfg`，配合 `os-prober` 把 Windows 或其他 Linux 的引导项补进 GRUB 菜单

引导逻辑复用 [arch-mini](https://github.com/mayloglog/arch-mini) 中 `calamares/scripts/calamares-final` 已验证过的 ESP 探测、`bios_grub` 补齐与 `grub-install` 参数。

- 普通用户直接运行即可：有图形会话时通过 `pkexec` 弹密码框提权，否则通过 `sudo` 提权，无需预先手动 `sudo`
- 宿主环境可以是 Live ISO 或任意已安装的 Linux；优先用 `arch-chroot`，没有时自动降级为 `chroot` + 手动 bind mount
- 拒绝修改**当前正在运行系统**的 `/`、`/boot`、`/boot/efi` 分区；BIOS 模式下若目标磁盘与当前系统同盘，会额外要求确认
- 不修改 mkinitcpio、用户权限、sudoers、网络或已安装包
- `GRUB_DISABLE_OS_PROBER=false` 只在本次 `grub-mkconfig` 期间临时生效，结束后自动恢复 `/etc/default/grub`

## 图形界面与依赖

| 后端 | 触发条件 | 体验 |
|---|---|---|
| **yad**（推荐） | `DISPLAY` 存在且已装 `yad` | 单个表单同时选择 EFI / `/` / `/boot` / `/home`、引导模式、操作类型、os-prober 开关 |
| **zenity** | 无 yad 但有 `zenity` | 分步列表依次选择各分区 |
| **终端** | 两者都没有（SSH/无头） | 编号列表 + 文本提示，零额外依赖 |

Arch Live ISO 默认未装 GUI 工具，按需安装：

```bash
pacman -S yad      # 推荐；或 pacman -S zenity
```

GUI 后端只负责弹窗与选择，**真正写引导的是 `grub-install`、`grub-mkconfig`、`parted`**。

## Arch 安装包（PKGBUILD）

仓库附带 `PKGBUILD`，在 Arch / Manjaro 上从源码目录直接打包，无需联网下载源码：

```bash
cd universal-boot-repair
makepkg -s                                        # 生成通用包
sudo pacman -U universal-boot-repair-0.1.0-3-any.pkg.tar.zst
# 或一步打包并安装：makepkg -si
```

安装后的命令为 `/usr/bin/boot-repair`，库文件位于 `/usr/share/boot-repair/lib/`。建议一并安装 GUI 与多系统检测依赖：

```bash
sudo pacman -S yad os-prober
```

## 用法

```bash
# 直接运行（普通用户即可，自动提权）：打开分区选择界面，自动挂载所选分区、修复、退出时自动卸载
boot-repair.sh

# 只预览计划，不挂载也不写入
boot-repair.sh --dry-run

# 分区已手动挂载好的高级用法
mount /dev/nvme0n1p2 /mnt
mount /dev/nvme0n1p1 /mnt/boot/efi     # FAT32 ESP
boot-repair.sh --root /mnt --mode uefi --action menu

# BIOS / Legacy
boot-repair.sh --root /mnt --mode bios --disk /dev/sda
```

常用参数：

| 参数 | 说明 |
|---|---|
| `--root DIR` | 使用已挂载的目标根（跳过分区选择 UI） |
| `--esp / --boot / --home DEV` | 配合 `--root` 挂载额外分区 |
| `--mode auto\|uefi\|bios` | 覆盖界面选择的引导模式；`auto` 按当前 Live 启动方式推断 |
| `--action install\|menu` | `install`=重装引导器+重建菜单；`menu`=仅重建菜单 |
| `--disk DEV` | BIOS 模式的目标磁盘；省略时由根分区推导 |
| `--ui auto\|yad\|zenity\|cli` | 强制指定交互后端 |
| `--yes` | 跳过确认框 |
| `--dry-run` | 只打印计划 |

## UEFI 与 BIOS 的处理细节

- **UEFI**：用 `findmnt -o FSTYPE` 在 `/boot/efi` 和 `/boot` 探测 FAT32 ESP（兼容用户把 ESP 直接挂到 `/boot`），执行 `grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck` 并校验 `EFI/BOOT/BOOTX64.EFI`。`--removable` 保证 NVRAM 启动项丢失或换机后仍可从固件默认路径启动。
- **BIOS + GPT**：若缺 `bios_grub` 分区，`grub-install` 会因 blocklists 不可靠而拒绝。脚本在用户确认后，用 `parted -m -s <disk> unit s print free` 找首分区前空闲区创建 1–2 MiB 分区并打上 `bios_grub` 标记，再执行 `grub-install --target=i386-pc --recheck <disk>`。
- **挂载与清理**：按 `/` → `/boot` → `/boot/efi` → `/home` 顺序挂到 `/mnt/boot-repair-target`，退出时逆序卸载；若所选分区已被 Live 挂载到其他位置会提示先卸载，避免冲突。
- **补齐引导项**：勾选 `os-prober` 时，目标系统需安装 `os-prober`（`pacman -S os-prober`）才能扫出 Windows 与其他 Linux；缺少时会给出警告而不中断。

## 安全边界（首版）

- **仅支持 Arch / Manjaro 目标系统**；不支持 LUKS 解锁、Btrfs 子卷自动发现、LVM、软 RAID、systemd-boot、Windows BCD 修复。
- 会覆盖 ESP 的 `EFI/BOOT/BOOTX64.EFI` 或目标磁盘 MBR / BIOS Boot Partition，执行前均有确认提示。
- 可从任意 Linux 环境运行，但**禁止选择当前运行系统正在使用的 `/`、`/boot`、`/boot/efi` 分区**；请挂载另一块硬盘上的目标系统后再修复。BIOS 模式下若目标磁盘与当前系统同盘，会额外提示确认（覆盖 MBR 可能影响当前系统启动）。

## 文件结构

```
boot-repair.sh          # 主程序：参数解析、交互后端、流程编排
lib/partition-ui.sh     # 分区扫描、yad/zenity/CLI 选择、挂载与卸载管理
lib/grub-common.sh      # ESP 探测、bios_grub 补齐、grub-install / grub-mkconfig 封装
README.md
```

## 后续计划

- 在真实 UEFI 与 BIOS + GPT 虚拟机上验证，并补充失败回滚说明
- 增加桌面启动器（`.desktop`），方便 Live 桌面用户直接点开
- 评估 Ubuntu / Fedora 的 GRUB 与 BLS 适配，以及 Windows 侧 BCD 修复器
- 视需求评估 Btrfs 子卷自动挂载与 systemd-boot
