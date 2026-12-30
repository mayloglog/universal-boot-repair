# universal-boot-repair

> **通用启动修复器**：支持 **Arch / Manjaro** 与 **Ubuntu / Debian / Linux Mint 系**目标系统，可从任意 Linux 环境（Live ISO 或已安装系统）运行。界面支持英语 / 简体中文 / 繁体中文自动切换。LUKS / Btrfs 子卷 / LVM / Windows BCD 尚不支持。

## 它做什么

在本机挂载另一块硬盘上的 Linux 系统后，**通过图形界面手动选择 EFI 分区、根分区 `/`、独立 `/boot` 与 `/home` 分区**，一键完成以下三种操作之一：

1. **重装 GRUB 引导器并重建菜单**：把 GRUB 写回 ESP 或磁盘 MBR，再重建 `grub.cfg`
2. **仅重建 GRUB 菜单（补齐引导项）**：不执行 `grub-install`、不覆盖 EFI 引导文件与 MBR，只按 `/etc/grub.d` 模板重建 `grub.cfg`，配合 `os-prober` 把 Windows 或其他 Linux 的引导项补进 GRUB 菜单
3. **仅新增启动项（保持已有 GRUB 不动，只追加一条）**：既不执行 `grub-install`，也不重建整个 `grub.cfg`；在选定 `grub.cfg` 末尾追加一条指向所选中根分区的 `menuentry`，追加前自动备份原文件，已有菜单行逐字节不变。适合 GRUB 已能正常启动、只想补一条其他 Linux 启动项的场景

引导逻辑复用 [arch-mini](https://github.com/mayloglog/arch-mini) 中 `calamares/scripts/calamares-final` 已验证过的 ESP 探测、`bios_grub` 补齐与 `grub-install` 参数。

- 普通用户直接运行即可：有图形会话时通过 `pkexec` 弹密码框提权，否则通过 `sudo` 提权，无需预先手动 `sudo`
- 宿主环境可以是 Live ISO 或任意已安装的 Linux；优先用 `arch-chroot`，没有时自动降级为 `chroot` + 手动 bind mount（Ubuntu/Debian 宿主无需 `arch-chroot`）
- 按**目标系统** `/etc/os-release` 自动适配：Arch/Manjaro 用 `grub-mkconfig`，Ubuntu/Debian 系优先用 `update-grub`；缺包提示、内核/initrd 命名与 Secure Boot 处理均按发行版家族区分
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
- 表单自动识别 **新语法 yad（7.x / 15.x，`--field=LABEL:TYPE` + 位置参数默认值）** 与旧版 yad（`:VALUE` 语法），不依赖单一版本号判断

| 后端 | 触发条件 | 体验 |
|---|---|---|
| **yad**（推荐） | `DISPLAY` 存在且已装 `yad` | 单个表单完成分区选择、模式/操作选择、扫描按钮与详细说明按钮 |
| **zenity** | 无 yad 但有 `zenity` | 分步列表依次选择各分区，并提供扫描确认与警告提示 |
| **终端** | 两者都没有（SSH/无头） | 编号列表 + 文本提示，零额外依赖 |

安装包会把 `yad`、`os-prober`、`parted`、`grub` 等运行依赖作为正式依赖自动装上，无需手动补装；无 GUI 时自动降级 zenity / 终端。

GUI 后端只负责弹窗与选择，**真正写引导的是 `grub-install`、`grub-mkconfig`、`parted`**。

## 界面语言（i18n）

初始支持 **英语 `en`、简体中文 `zh_CN`、繁体中文 `zh_TW`**，界面语言随系统语言自动设置：

- 识别顺序：`BOOT_REPAIR_LANG` > `LANGUAGE` > `LC_ALL` > `LC_MESSAGES` > `LANG` > `locale`
- `zh_CN / zh_SG / zh-Hans*` → 简体；`zh_TW / zh_HK / zh_MO / zh-Hant*` → 繁体；其余 → 英语
- 自动提权（`sudo` / `pkexec`）时会透传已识别的语言，不会因提权重置为英文
- 手动覆盖：`boot-repair --lang zh_TW` 或 `BOOT_REPAIR_LANG=en boot-repair`

翻译目录位于 `lib/locale/`，新增语言只需增加一份同键名的 `lib/locale/<lang>.sh` 并在 PKGBUILD 中安装。

## 一键构建与安装

`./build.sh` 自动识别宿主发行版，把可分发产物输出到 `dist/`：

```bash
cd universal-boot-repair
./build.sh            # Arch 宿主：.pkg.tar.zst + 便携 .tar.zst；Ubuntu/Debian 宿主：.deb + 便携 .tar.zst
./build.sh --arch     # 仅构建 Arch/Manjaro .pkg.tar.zst（makepkg）
./build.sh --deb      # 仅构建 Debian/Ubuntu .deb（dpkg-deb，无需 root）
./build.sh --bundle   # 仅构建便携源码 .tar.zst（内含 install.sh，自动装依赖）
./build.sh --all      # 构建所有格式
```

| 产物 | 安装方式 | 自动安装的依赖 |
|---|---|---|
| `dist/universal-boot-repair-0.1.0-5-any.pkg.tar.zst` | `sudo pacman -U dist/universal-boot-repair-0.1.0-5-any.pkg.tar.zst` | `bash util-linux parted yad os-prober grub` |
| `dist/universal-boot-repair_0.1.0-5_all.deb` | `sudo apt install ./dist/universal-boot-repair_0.1.0-5_all.deb` | `bash util-linux parted yad os-prober grub-common grub2-common` |
| `dist/universal-boot-repair-0.1.0-5-any.tar.zst` | 解压后 `./install.sh` | 按宿主自动调用 `pacman` 或 `apt-get` |

安装后的命令为 `/usr/bin/boot-repair`，库文件与语言目录位于 `/usr/share/boot-repair/lib/`，文档位于 `/usr/share/doc/universal-boot-repair/`。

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
- **补齐引导项**：点击「扫描其他系统」时，宿主需安装 `os-prober`；目标系统重建菜单时同样需要 `os-prober`（Arch：`pacman -S os-prober`；Ubuntu/Debian：`apt install os-prober`）才能扫出 Windows 与其他 Linux，缺少时给出警告而不中断。
- **Ubuntu / Debian 系**：重建菜单优先调用 `update-grub`（`grub2-common` 提供），以正确处理 `/etc/default/grub.d` 片段；UEFI 模式下若宿主启用 Secure Boot，会尽量复用 ESP 上已签名的 `shimx64.efi`，避免写入未签名 `BOOTX64.EFI` 被固件拒绝。
- **仅新增启动项**：读取目标 `/boot` 下的 `vmlinuz-*` 与对应 initramfs，按根分区与 `/boot` 分区的 UUID 生成 `search` + `linux` + `initrd` 菜单项；追加前备份为 `grub.cfg.boot-repair.bak.<时间戳>`，同一根分区 UUID 重复执行会提示已存在而不重复追加。注意：若宿主机以后重新运行 `grub-mkconfig`，直接追加到 `grub.cfg` 的条目会被覆盖，需要再执行一次本操作。

## 安全边界（首版）

- **目标系统支持 Arch / Manjaro 与 Ubuntu / Debian / Linux Mint 系**；不支持 LUKS 解锁、Btrfs 子卷自动发现、LVM、软 RAID、systemd-boot、Windows BCD 修复。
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
lib/distro.sh               # 目标发行版识别与依赖/Secure Boot 适配
lib/partition-ui.sh         # 分区扫描、yad/zenity/CLI 选择、挂载与卸载管理
lib/ui-dialogs.sh           # 扫描其他系统 / 详细说明 按钮弹窗
lib/grub-common.sh          # ESP 探测、bios_grub 补齐、grub-install、追加启动项
build.sh                    # 一键构建入口（自动识别宿主发行版）
build-deb.sh                # Debian/Ubuntu .deb 构建脚本
install.sh                  # 便携 .tar.zst 包安装脚本（自动装依赖）
PKGBUILD                    # Arch 包元数据
debian/control              # .deb 元数据与自动依赖
docs/PITFALLS.zh-CN.md      # 本机与测试机踩坑记录
README.md
```

## 后续计划

- 在真实 UEFI 与 BIOS + GPT 虚拟机上验证，并补充失败回滚说明
- 增加桌面启动器（`.desktop`），方便 Live 桌面用户直接点开
- `add` 操作同步写入 `/etc/grub.d/55_boot-repair`，避免宿主更新内核后追加条目被覆盖
- 评估 Fedora 的 BLS 适配，以及 Windows 侧 BCD 修复器
- 视需求评估 Btrfs 子卷自动挂载与 systemd-boot

## 相关文档

- [本机与测试机踩坑记录](docs/PITFALLS.zh-CN.md)
