# universal-boot-repair

> **通用启动修复器（草稿 DRAFT）**：先从 Arch / Manjaro 端做起，后续再扩展到其他发行版与平台。可从任意 Linux 环境（Live ISO 或已安装系统）运行，尚未实机验证，接口与行为可能在后续改动。

## 它做什么

在本机挂载另一块硬盘上的 Linux 系统后，**通过图形界面手动选择 EFI 分区、根分区 `/`、独立 `/boot` 与 `/home` 分区**，一键完成以下三种操作之一：

1. **重装 GRUB 引导器并重建菜单**：把 GRUB 写回 ESP 或磁盘 MBR，再重建 `grub.cfg`
2. **仅重建 GRUB 菜单（补齐引导项）**：不执行 `grub-install`、不覆盖 EFI 引导文件与 MBR，只按 `/etc/grub.d` 模板重建 `grub.cfg`，配合 `os-prober` 把 Windows 或其他 Linux 的引导项补进 GRUB 菜单
3. **仅新增启动项（保持已有 GRUB 不动，只追加一条）**：既不执行 `grub-install`，也不重建整个 `grub.cfg`；在选定 `grub.cfg` 末尾追加一条指向所选中根分区的 `menuentry`，追加前自动备份原文件，已有菜单行逐字节不变。适合 GRUB 已能正常启动、只想补一条其他 Linux 启动项的场景

引导逻辑复用 [arch-mini](https://github.com/mayloglog/arch-mini) 中 `calamares/scripts/calamares-final` 已验证过的 ESP 探测、`bios_grub` 补齐与 `grub-install` 参数。

- 普通用户直接运行即可：有图形会话时通过 `pkexec` 弹密码框提权，否则通过 `sudo` 提权，无需预先手动 `sudo`
- 宿主环境可以是 Live ISO 或任意已安装的 Linux；优先用 `arch-chroot`，没有时自动降级为 `chroot` + 手动 bind mount
- 拒绝修改**当前正在运行系统**的 `/`、`/boot`、`/boot/efi` 分区；BIOS 模式下若目标磁盘与当前系统同盘，会额外要求确认
- 不修改 mkinitcpio、用户权限、sudoers、网络或已安装包
- `GRUB_DISABLE_OS_PROBER=false` 只在本次 `grub-mkconfig` 期间临时生效，结束后自动恢复 `/etc/default/grub`

## 图形界面

- **功能说明与警告**：表单顶部详细说明软件功能、覆盖 EFI/MBR 的风险，并提示先用磁盘检查工具（GParted、GNOME 磁盘、KDE 分区管理器）或 `lsblk -f` 核对分区具体名称
- **行内说明**：引导模式、操作、启动项写入位置、详细说明按钮上方均直接显示对应说明文字，不必悬停或打开弹窗即可看到各选项行为
- **底部两个功能按钮**：「覆盖修复（选择 EFI）」按上方所选操作执行重装引导器或仅重建菜单；「新增修复（选择 EFI）」始终只追加一条启动项、不动现有 GRUB 与菜单。UEFI 模式下要求先选择 EFI 分区
- **「扫描其他系统」按钮**：一键在本机运行 `os-prober`，弹窗列出检测到的 Windows / 其他 Linux，并在后续重建菜单时启用 `os-prober`；未安装 `os-prober` 时会给出安装提示
- **「查看详细说明」按钮**：弹出三种操作区别、UEFI/BIOS 细节与警告的完整说明
- **「启动项写入位置」**：`仅新增启动项` 时可选择写入当前系统 `/boot/grub/grub.cfg`（可立即引导另一块盘）或目标系统 `/boot/grub/grub.cfg`（保留目标原菜单）
- 表单同时兼容 **yad ≥ 15**（`--field=LABEL:TYPE` + 位置参数默认值）与旧版 yad（`:VALUE` 语法）

| 后端 | 触发条件 | 体验 |
|---|---|---|
| **yad**（推荐） | `DISPLAY` 存在且已装 `yad` | 单个表单完成分区选择、模式/操作选择、扫描按钮与详细说明按钮 |
| **zenity** | 无 yad 但有 `zenity` | 分步列表依次选择各分区，并提供扫描确认与警告提示 |
| **终端** | 两者都没有（SSH/无头） | 编号列表 + 文本提示，零额外依赖 |

Arch Live ISO 默认未装 GUI 工具，按需安装：

```bash
pacman -S yad      # 推荐；或 pacman -S zenity
```

GUI 后端只负责弹窗与选择，**真正写引导的是 `grub-install`、`grub-mkconfig`、`parted`**。

## 界面语言（i18n）

初始支持 **英语 `en`、简体中文 `zh_CN`、繁体中文 `zh_TW`**，界面语言随系统语言自动设置：

- 识别顺序：`BOOT_REPAIR_LANG` > `LANGUAGE` > `LC_ALL` > `LC_MESSAGES` > `LANG` > `locale`
- `zh_CN / zh_SG / zh-Hans*` → 简体；`zh_TW / zh_HK / zh_MO / zh-Hant*` → 繁体；其余 → 英语
- 自动提权（`sudo` / `pkexec`）时会透传已识别的语言，不会因提权重置为英文
- 手动覆盖：`boot-repair --lang zh_TW` 或 `BOOT_REPAIR_LANG=en boot-repair`

翻译目录位于 `lib/locale/`，新增语言只需增加一份同键名的 `lib/locale/<lang>.sh` 并在 PKGBUILD 中安装。

## Arch 安装包（PKGBUILD）

仓库附带 `PKGBUILD`，在 Arch / Manjaro 上从源码目录直接打包，无需联网下载源码：

```bash
cd universal-boot-repair
makepkg -s                                        # 生成通用包
sudo pacman -U universal-boot-repair-0.1.0-5-any.pkg.tar.zst
# 或一步打包并安装：makepkg -si
```

安装后的命令为 `/usr/bin/boot-repair`，库文件与语言目录位于 `/usr/share/boot-repair/lib/`。建议一并安装 GUI 与多系统检测依赖：

```bash
sudo pacman -S yad os-prober
```

## 用法

```bash
# 直接运行（普通用户即可，自动提权）：打开分区选择界面，自动挂载所选分区、修复、退出时自动卸载
boot-repair

# 只预览计划，不挂载也不写入
boot-repair --dry-run

# 分区已手动挂载好的高级用法
mount /dev/nvme0n1p2 /mnt
mount /dev/nvme0n1p1 /mnt/boot/efi     # FAT32 ESP
boot-repair --root /mnt --mode uefi --action menu

# 只向当前系统 GRUB 菜单追加一条启动项（不动已有 GRUB 与菜单）
boot-repair --root /mnt --action add --grub-cfg /boot/grub/grub.cfg

# BIOS / Legacy
boot-repair --root /mnt --mode bios --disk /dev/sda
```

常用参数：

| 参数 | 说明 |
|---|---|
| `--root DIR` | 使用已挂载的目标根（跳过分区选择 UI） |
| `--esp / --boot / --home DEV` | 配合 `--root` 挂载额外分区 |
| `--mode auto\|uefi\|bios` | 覆盖界面选择的引导模式；`auto` 按当前 Live 启动方式推断 |
| `--action install\|menu\|add` | `install`=重装引导器+重建菜单；`menu`=仅重建菜单；`add`=仅追加一条启动项 |
| `--grub-cfg FILE` | `add` 操作追加到的 `grub.cfg`；可用 `host`（默认 `/boot/grub/grub.cfg`）、`target`（目标系统）或绝对路径 |
| `--disk DEV` | BIOS 模式的目标磁盘；省略时由根分区推导 |
| `--ui auto\|yad\|zenity\|cli` | 强制指定交互后端 |
| `--lang en\|zh_CN\|zh_TW` | 强制指定界面语言（默认随系统语言） |
| `--yes` | 跳过确认框 |
| `--dry-run` | 只打印计划 |

## UEFI 与 BIOS 的处理细节

- **UEFI**：用 `findmnt -o FSTYPE` 在 `/boot/efi` 和 `/boot` 探测 FAT32 ESP（兼容用户把 ESP 直接挂到 `/boot`），执行 `grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck` 并校验 `EFI/BOOT/BOOTX64.EFI`。`--removable` 保证 NVRAM 启动项丢失或换机后仍可从固件默认路径启动。
- **BIOS + GPT**：若缺 `bios_grub` 分区，`grub-install` 会因 blocklists 不可靠而拒绝。脚本在用户确认后，用 `parted -m -s <disk> unit s print free` 找首分区前空闲区创建 1–2 MiB 分区并打上 `bios_grub` 标记，再执行 `grub-install --target=i386-pc --recheck <disk>`。
- **挂载与清理**：按 `/` → `/boot` → `/boot/efi` → `/home` 顺序挂到 `/mnt/boot-repair-target`，退出时逆序卸载；若所选分区已被 Live 挂载到其他位置会提示先卸载，避免冲突。
- **补齐引导项**：点击「扫描其他系统」或勾选 os-prober 时，目标系统需安装 `os-prober`（`pacman -S os-prober`）才能扫出 Windows 与其他 Linux；缺少时会给出警告而不中断。
- **仅新增启动项**：读取目标 `/boot` 下的 `vmlinuz-*` 与对应 initramfs，按根分区与 `/boot` 分区的 UUID 生成 `search` + `linux` + `initrd` 菜单项；追加前备份为 `grub.cfg.boot-repair.bak.<时间戳>`，同一根分区 UUID 重复执行会提示已存在而不重复追加。注意：若宿主机以后重新运行 `grub-mkconfig`，直接追加到 `grub.cfg` 的条目会被覆盖，需要再执行一次本操作。

## 安全边界（首版）

- **仅支持 Arch / Manjaro 目标系统**；不支持 LUKS 解锁、Btrfs 子卷自动发现、LVM、软 RAID、systemd-boot、Windows BCD 修复。
- `install` 会覆盖 ESP 的 `EFI/BOOT/BOOTX64.EFI` 或目标磁盘 MBR / BIOS Boot Partition；`menu` 会重建 `grub.cfg`；`add` 只追加不覆盖（仍会先备份）。执行前均有确认提示。
- 可从任意 Linux 环境运行，但**禁止选择当前运行系统正在使用的 `/`、`/boot`、`/boot/efi` 分区**；请挂载另一块硬盘上的目标系统后再修复。BIOS 模式下若目标磁盘与当前系统同盘，会额外提示确认（覆盖 MBR 可能影响当前系统启动）。
- 操作前请用磁盘检查工具核对分区名称，并备份重要数据。

## 文件结构

```
boot-repair.sh              # 主程序：参数解析、自动提权、流程编排
lib/i18n.sh                 # 语言自动识别与翻译查找
lib/locale/en.sh            # 英语目录（兜底）
lib/locale/zh_CN.sh         # 简体中文目录
lib/locale/zh_TW.sh         # 繁体中文目录
lib/partition-ui.sh         # 分区扫描、yad/zenity/CLI 选择、挂载与卸载管理
lib/ui-dialogs.sh           # 扫描其他系统 / 详细说明 按钮弹窗
lib/grub-common.sh          # ESP 探测、bios_grub 补齐、grub-install、追加启动项
README.md
PKGBUILD
```

## 后续计划

- 在真实 UEFI 与 BIOS + GPT 虚拟机上验证，并补充失败回滚说明
- 增加桌面启动器（`.desktop`），方便 Live 桌面用户直接点开
- `add` 操作同步写入 `/etc/grub.d/55_boot-repair`，避免宿主更新内核后追加条目被覆盖
- 评估 Ubuntu / Fedora 的 GRUB 与 BLS 适配，以及 Windows 侧 BCD 修复器
- 视需求评估 Btrfs 子卷自动挂载与 systemd-boot
