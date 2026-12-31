# universal-boot-repair（简体中文说明）

> [English](../README.md) | 简体中文 | [用户指南](USER-GUIDE.zh-CN.md) | [EFI 分区清理方法](ESP-CLEANUP.zh-CN.md) | [本机与测试机踩坑记录](PITFALLS.zh-CN.md)

> **通用启动修复器**：支持 **Arch / Manjaro**、**Ubuntu / Debian / Linux Mint 系**与 **Fedora / RHEL / CentOS / Rocky / AlmaLinux 系**目标系统，可从任意 Linux 环境（Live ISO 或已安装系统）运行。界面支持英语 / 简体中文 / 繁体中文自动切换。LUKS / Btrfs 子卷 / LVM / Windows BCD 尚不支持。

> **灵感与现状**：本工程受到 **BOOTICE** 的 BCD 编辑功能启发，界面布局参考了 **BOOTICE**。**本工程仍需要大量测试，目前仅完善了 UI（及暂存/固化流程）**；写入 EFI 分区、NVRAM 或 `grub.cfg` 前请务必先备份。

## 它能做什么？

在本机或者Live CD中安装本程序后，你可以直观对GRUB/UEFI做出操作。
典型使用场景为**在Live CD中修复被Windows自动更新覆盖的GRUB启动项**。
也可以在你本机新增硬盘的时候直接把新增硬盘中已有Linux的分区写进当前GRUB启动引导。
或者为其他意外丢失GRUB的系统做引导修复。

本程序**通过图形界面手动选择 EFI 分区、根分区 `/`、独立 `/boot` 与 `/home` 分区**，一键完成以下三种操作之一：

1. **重装 GRUB 引导器并重建菜单**：把 GRUB 写回 ESP 或磁盘 MBR，再重建 `grub.cfg`
2. **仅重建 GRUB 菜单（补齐引导项）**：不执行 `grub-install`、不覆盖 EFI 引导文件与 MBR，只按 `/etc/grub.d` 模板重建 `grub.cfg`，配合 `os-prober` 把 Windows 或其他 Linux 的引导项补进 GRUB 菜单
3. **仅新增启动项（保持已有 GRUB 不动，只追加一条）**：既不执行 `grub-install`，也不重建整个 `grub.cfg`；在选定 `grub.cfg` 末尾追加一条指向所选中根分区的 `menuentry`，追加前自动备份原文件，已有菜单行逐字节不变。适合 GRUB 已能正常启动、只想补一条其他 Linux 启动项的场景

引导逻辑复用 [arch-mini](https://github.com/mayloglog/arch-mini) 中 `calamares/scripts/calamares-final` 已验证过的 ESP 探测、`bios_grub` 补齐与 `grub-install` 参数。

- 普通用户直接运行即可：有图形会话时通过 `pkexec` 弹密码框提权，否则通过 `sudo` 提权，无需预先手动 `sudo`
- 宿主环境可以是 Live ISO 或任意已安装的 Linux；优先用 `arch-chroot`，没有时自动降级为 `chroot` + 手动 bind mount（Ubuntu/Debian 宿主无需 `arch-chroot`）
- 按**目标系统** `/etc/os-release` 自动适配：Arch/Manjaro 用 `grub-mkconfig`，Ubuntu/Debian 系优先用 `update-grub`，Fedora/RHEL 系用 `grub2-mkconfig -o /boot/grub2/grub.cfg`；缺包提示、内核/initrd 命名与 Secure Boot 处理均按发行版家族区分
- 既能修复**当前运行系统自身的 EFI/GRUB**，也能修复其它硬盘上的目标系统：选择本机 `/`、`/boot`、`/boot/efi` 时需额外确认（CLI 可传 `--allow-running` / `--yes`）；BIOS 模式下若目标磁盘与当前系统同盘，会额外要求确认
- 不修改 mkinitcpio、用户权限、sudoers、网络或已安装包
- `GRUB_DISABLE_OS_PROBER=false` 只在本次 `grub-mkconfig` 期间临时生效，结束后自动恢复 `/etc/default/grub`

## 图形界面

![通用启动修复器英文界面](ui-en.png)

*英文界面：左栏顶部 UEFI/GRUB 切换与「选择 EFI 分区」、BOOTICE 风格启动顺序工具栏、备份/恢复按钮与右侧分区选择修复表单。*

- **功能说明与警告**：表单顶部详细说明软件功能、覆盖 EFI/MBR 的风险，并提示先用磁盘检查工具（GParted、GNOME 磁盘、KDE 分区管理器）或 `lsblk -f` 核对分区具体名称
- **行内说明**：引导模式、操作、启动项写入位置、详细说明按钮上方均直接显示对应说明文字，不必悬停或打开弹窗即可看到各选项行为
- **底部仅保留一个安全功能按钮**：「新增修复（选择 EFI）」始终只追加一条启动项、不动现有 GRUB 与菜单。UEFI 模式下要求先选择 EFI 分区。风险较高的「覆盖修复」按钮已移除，重装引导器/重建菜单仅可通过命令行 `--action` 使用
- **「扫描其他系统」按钮**：一键在本机运行 `os-prober`，弹窗列出检测到的 Windows / 其他 Linux，并在后续重建菜单时启用 `os-prober`；未安装 `os-prober` 时会给出安装提示
- **左侧 EFI 已有系统列表框**（BOOTICE 风格、只读）：主窗口采用自绘 GTK3 面板（`lib/gtk-panel.py`，PyGObject），左侧常驻显示自动识别的 EFI 分区中已有启动项，右侧为分区选择与修复表单。表单底部的「查看 EFI 已有系统」按钮可查看任意 EFI 分区的同类只读列表。可识别 Windows Boot Manager 及 BCD 菜单标题、GRUB、Secure Boot shim、systemd-boot `loader/entries`、`grub.cfg` 菜单项、`EFI/BOOT/BOOTX64.EFI` 及匹配的 `efibootmgr` 固件启动项；选中条目后点「属性详情」可查看启动设备、启动分区、GUID、启动文件、系统路径与备注。全程只读，不会修改 EFI 分区内容
- **BOOTICE 风格启动顺序工具栏**（全部调用原生命令）：「UEFI / GRUB」两个切换按钮位于左栏顶部标题下方、启动项列表正上方（即红框位置）；底部左侧为缩小后的「↑ / ↓ / 默认 / 删除 / 超时 / 更新 GRUB/EFI」，与右侧修复按钮明显分开，对 UEFI 与 GRUB 两个视图均可用。「↑ / ↓ / 默认 / 删除 / 超时」先暂存更改：UEFI 视图调整固件 BootOrder、标记待删除启动项与固件超时；GRUB 视图调整顶层菜单项顺序、默认启动项、标记待删除启动项与 `GRUB_TIMEOUT`。点击「删除」会弹出确认对话框，提示「需要点击更新GRUB/EFI才生效，点击取消即可恢复。」；待删除项以删除线显示在列表末尾，点击对话框「取消」、主窗口「取消」或按 Esc 均可丢弃暂存并恢复。「更新 GRUB/EFI」通过 `efibootmgr -b <编号> -B`（删除）、`efibootmgr -o`、`efibootmgr -t` 固化暂存的 EFI 更改，调用本机 `update-grub` / `grub-mkconfig` / `grub2-mkconfig` 重建 GRUB 菜单，并把暂存的 GRUB 顺序/默认/超时/删除写入 `/etc/default/grub` 与 `grub.cfg`（以菜单标题作为稳定标识，重排后默认项不会错位）。工具栏操作与视图切换不会丢失右侧表单选择。这些按钮只作用于当前运行的本机系统；非 UEFI 或未安装 `efibootmgr` 时 UEFI 视图会给出明确提示。GRUB 视图在列表上方提供「隐藏 GRUB 菜单」开关，用于切换 `GRUB_TIMEOUT_STYLE`（`hidden` / `menu`），拨动后同样需要点击「更新 GRUB/EFI」才生效（关闭隐藏时会确保超时不为 0，保证开机看到选择界面）。同理，UEFI 视图的删除操作也必须在 UEFI 视图下点击「更新 GRUB/EFI」才会真正写入 NVRAM
- **跨盘 EFI 分区选择与 GRUB 启动项编辑**：左栏顶部红框中的「选择 EFI 分区」按钮可选择任意 FAT/FAT32 EFI 分区（包括其它硬盘上的 ESP），并自动同步右侧表单的「EFI 分区」。GRUB 视图随后解析该 ESP 上的真实 `grub.cfg`（Ubuntu/Debian/Fedora 的 ESP 通常只有 `search.fs_uuid` + `configfile` 跳转存根，会自动跟随到目标根分区的 `/boot/grub/grub.cfg`）。**双击 GRUB 列表中的选项**弹出详情与编辑窗口，可修改菜单标题、`linux` 行、`initrd` 行及其它菜单语句；保存时回写所选目标的 `grub.cfg` 并自动生成 `.ubr-bak` 备份。上移/下移/默认/超时暂存与「更新 GRUB/EFI」同样作用于所选目标，不会重建本机 GRUB 菜单，也不会改动本机的 `/etc/default/grub` 与 `/boot/grub/grub.cfg`
- **「备份 GRUB/EFI」/「恢复 GRUB/EFI」按钮**：「备份」弹出文件保存框，可把备份存到硬盘任意位置，生成 `.tar.gz` 压缩包，包含 ESP 的 `EFI/` 引导文件、`efibootmgr -v` 与 BootOrder/Timeout 固件快照、GRUB 配置文件（`/etc/default/grub`、`grub.cfg`、`grubenv` 与固化状态）；「恢复」弹出文件读取框，显示备份摘要并二次确认后写回文件（当前版本先另存为 `.ubr-bak`），用原生 `efibootmgr -c` 重建缺失的 `Boot####` 项，再用 `efibootmgr -o` / `-t` 恢复顺序与超时。恢复过程不调用 `update-grub`，避免还原的 `grub.cfg` 被重建覆盖；两者均遵循「选择 EFI 分区」所选目标（仅指文件，NVRAM 固件项属于当前运行的本机，恢复时始终由本机 `efibootmgr` 写入）
- **「重建 EFI」按钮**：当固件启动项丢失（如 EFI 分区被误清）时恢复 Linux 引导。默认自动选用检测到的 LiveCD / 宿主机 EFI 来源（可改选其它 EFI 目录、备份或安装 ISO），把引导文件复制并 SHA-256 校验后写入所选 ESP 的 `EFI/<启动项名称>/`，安装通用 `EFI/BOOT/BOOTX64.EFI`（原有文件先另存 `.ubr-bak-*`），再用 `efibootmgr -c` 重建 NVRAM 启动项；可选填写已挂载的 Linux 根目录以 chroot 重装 GRUB。全程不删除 ESP 上已有文件
- **删除 UEFI 启动项时的 ESP 防护**：UEFI 视图存在待删除项时，点击「更新 GRUB/EFI」会询问是否同时把这些 NVRAM 项精确指向的 ESP 引导文件备份并移出；备份目录由 GTK 文件夹选择对话框在 ESP 之外自行指定，先复制并 SHA-256 校验再删除。这样可防止部分主板重启时重扫 ESP 复活已删启动项，同时按精确路径与「其它启动项仍引用文件」保护集避免误伤其它系统
- **「查看详细说明」按钮**：弹出三种操作区别、UEFI/BIOS 细节与警告的完整说明
- **「启动项写入位置」**：`仅新增启动项` 时可选择写入当前系统的 `grub.cfg`（Arch/Debian 为 `/boot/grub/grub.cfg`、Fedora/RHEL 为 `/boot/grub2/grub.cfg`，可立即引导另一块盘）或目标系统的 `grub.cfg`（保留目标原菜单）
- 所有图形界面（主面板、详细说明、扫描结果、EFI 启动项浏览、GRUB 启动项编辑、确认框与文件选择框）统一采用 GTK3 后端（`lib/gtk-panel.py` + `lib/gtk-dialogs.py`），不再依赖 `yad` 或 `zenity`

| 后端 | 触发条件 | 体验 |
|---|---|---|
| **GTK3**（GUI） | `DISPLAY` 存在且已装 `python3-gi` + `gir1.2-gtk-3.0`（Arch/Fedora 为 `python-gobject` + `gtk3`） | 自绘主窗口：左栏顶部 UEFI/GRUB 标签与「选择 EFI 分区」、底部 BOOTICE 工具栏、右侧修复表单、双击 GRUB 项编辑详情，以及统一 GTK3 辅助弹窗 |
| **终端** | 无 `DISPLAY` 或缺少 PyGObject/GTK3（SSH/无头） | 编号列表 + 文本提示，零 GUI 依赖 |

安装包会把 `os-prober`、`parted`、`grub`/`grub2-tools`、`python3-gi` / `gir1.2-gtk-3.0`（或 `python-gobject` + `gtk3`）等运行依赖作为正式依赖自动装上，无需手动补装；无 GUI 时自动降级终端。

GUI 后端只负责弹窗与选择，**真正写引导的是 `grub-install` / `grub2-install`、`grub-mkconfig` / `grub2-mkconfig`、`parted`**。

## 界面语言（i18n）

初始支持 **英语 `en`、简体中文 `zh_CN`、繁体中文 `zh_TW`**，界面语言随系统语言自动设置：

- 识别顺序：`BOOT_REPAIR_LANG` > `LANGUAGE` > `LC_ALL` > `LC_MESSAGES` > `LANG` > `locale`
- `zh_CN / zh_SG / zh-Hans*` → 简体；`zh_TW / zh_HK / zh_MO / zh-Hant*` → 繁体；其余 → 英语
- 自动提权（`sudo` / `pkexec`）时会透传已识别的语言，不会因提权重置为英文
- 手动覆盖：`boot-repair --lang zh_TW` 或 `BOOT_REPAIR_LANG=en boot-repair`

翻译目录位于 `lib/locale/`，新增语言只需增加一份同键名的 `lib/locale/<lang>.sh` 并在 `arch/PKGBUILD`、`debian/build-deb.sh` 与 `fedora/universal-boot-repair.spec` 中安装。

## 一键构建与安装

`./build.sh` 自动识别宿主发行版，把可分发产物输出到 `dist/`：

```bash
cd universal-boot-repair
./build.sh            # Arch 宿主：.pkg.tar.zst；Debian 宿主：.deb；Fedora 宿主：.rpm；均附带便携 .tar.zst
./build.sh --arch     # 仅构建 Arch/Manjaro .pkg.tar.zst（makepkg）
./build.sh --deb      # 仅构建 Debian/Ubuntu .deb（dpkg-deb，无需 root）
./build.sh --rpm      # 仅构建 Fedora/RHEL .rpm（rpmbuild，需 rpm-build）
./build.sh --appimage # 构建可离线运行的 .AppImage（构建时需 appimagetool）
./build.sh --bundle   # 仅构建便携源码 .tar.zst（内含 install.sh，自动装依赖）
./build.sh --all      # 构建所有格式
```

| 产物 | 安装方式 | 自动安装的依赖 |
|---|---|---|
| `dist/universal-boot-repair-0.2.0-1-any.pkg.tar.zst` | `sudo pacman -U dist/universal-boot-repair-0.2.0-1-any.pkg.tar.zst` | `bash util-linux parted os-prober grub python-gobject gtk3` |
| `dist/universal-boot-repair_0.2.0-1_all.deb` | `sudo apt install ./dist/universal-boot-repair_0.2.0-1_all.deb` | `bash util-linux parted os-prober grub-common grub2-common python3-gi gir1.2-gtk-3.0` |
| `dist/universal-boot-repair-0.2.0-1.fc*.noarch.rpm` | `sudo dnf install ./dist/universal-boot-repair-0.2.0-1.fc*.noarch.rpm` | `bash util-linux parted os-prober grub2-tools python3-gobject gtk3`（推荐 `grub2-efi-x64`、`shim-x64`、`grub2-pc`、`dosfstools`、`gdisk`） |
| `dist/universal-boot-repair-0.2.0-1-any.tar.zst` | 解压后 `./install.sh` | 按宿主自动调用 `pacman` / `apt-get` / `dnf` |
| `dist/universal-boot-repair-0.2.0-1-x86_64.AppImage` | `chmod +x` 后直接运行（免安装、免联网、免 FUSE） | 自解压单文件镜像，自带本工程脚本/语言包/适配层；宿主仍需 `util-linux`、`parted`、`efibootmgr`、`grub*`、`python3-gi`/`gtk3` 等原生工具来操作真实磁盘与固件 |

默认 `./build.sh --appimage` 生成**自解压单文件镜像**，不需要 `libfuse.so.2` 也不需要 `appimagetool`，可直接拷到无网络的救援环境运行。若需生成标准 AppImage，用 `./appimage/build-appimage.sh --standard`（把 `appimagetool-x86_64.AppImage` 放到 `appimage/` 或设置 `APPIMAGETOOL`）；标准格式运行时依赖 `libfuse.so.2`（Arch：`fuse2`；Debian/Ubuntu：`libfuse2`；Fedora：`fuse-libs`），缺少该库时可用 `APPIMAGE_EXTRACT_AND_RUN=1` 或 `./appimage/run-appimage.sh [AppImage 路径]` 启动。

安装后可在桌面**程序菜单**中搜索「Boot Repair / 启动修复器」直接启动（启动器为 `/usr/share/applications/boot-repair.desktop`，点击后会自动弹密码框提权）。命令行入口为 `/usr/bin/boot-repair`，公用库与语言目录位于 `/usr/share/boot-repair/lib/`，平台适配位于 `/usr/share/boot-repair/{arch,debian,fedora}/`，文档位于 `/usr/share/doc/universal-boot-repair/`。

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
boot-repair --root /mnt --action add --grub-cfg host

# BIOS / Legacy
boot-repair --root /mnt --mode bios --disk /dev/sda

# 修复本机自身的 EFI/GRUB（需显式确认，请先备份）
boot-repair --root / --allow-running --action menu
```

常用参数：

| 参数 | 说明 |
|---|---|
| `--root DIR` | 使用已挂载的目标根（跳过分区选择 UI） |
| `--esp / --boot / --home DEV` | 配合 `--root` 挂载额外分区 |
| `--mode auto\|uefi\|bios` | 覆盖界面选择的引导模式；`auto` 按当前 Live 启动方式推断 |
| `--action install\|menu\|add` | `install`=重装引导器+重建菜单；`menu`=仅重建菜单；`add`=仅追加一条启动项 |
| `--grub-cfg FILE` | `add` 操作追加到的 `grub.cfg`；可用 `host`（默认，自动探测本机 `/boot/grub2/grub.cfg` 或 `/boot/grub/grub.cfg`）、`target`（目标系统）或绝对路径 |
| `--disk DEV` | BIOS 模式的目标磁盘；省略时由根分区推导 |
| `--ui auto\|gtk\|cli` | 强制指定交互后端（`yad`/`zenity` 作为旧别名映射到 `gtk`） |
| `--lang en\|zh_CN\|zh_TW` | 强制指定界面语言（默认随系统语言） |
| `--yes` | 跳过确认框 |
| `--allow-running` | 允许 `--root /` 直接修复本机 EFI/GRUB，跳过额外警告确认 |
| `--dry-run` | 只打印计划 |

## UEFI 与 BIOS 的处理细节

- **UEFI**：用 `findmnt -o FSTYPE` 在 `/boot/efi` 和 `/boot` 探测 FAT32 ESP（兼容用户把 ESP 直接挂到 `/boot`），执行 `grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck` 并校验 `EFI/BOOT/BOOTX64.EFI`。`--removable` 保证 NVRAM 启动项丢失或换机后仍可从固件默认路径启动。
- **BIOS + GPT**：若缺 `bios_grub` 分区，`grub-install` 会因 blocklists 不可靠而拒绝。脚本在用户确认后，用 `parted -m -s <disk> unit s print free` 找首分区前空闲区创建 1–2 MiB 分区并打上 `bios_grub` 标记，再执行 `grub-install --target=i386-pc --recheck <disk>`。
- **挂载与清理**：按 `/` → `/boot` → `/boot/efi` → `/home` 顺序挂到 `/mnt/boot-repair-target`，退出时逆序卸载；若所选分区已被 Live 挂载到其他位置会提示先卸载，避免冲突。
- **补齐引导项**：点击「扫描其他系统」时，宿主需安装 `os-prober`；目标系统重建菜单时同样需要 `os-prober`（Arch：`pacman -S os-prober`；Ubuntu/Debian：`apt install os-prober`；Fedora：`dnf install os-prober`）才能扫出 Windows 与其他 Linux，缺少时给出警告而不中断。
- **Ubuntu / Debian 系**：重建菜单优先调用 `update-grub`（`grub2-common` 提供），以正确处理 `/etc/default/grub.d` 片段；UEFI 模式下若宿主启用 Secure Boot，会尽量复用 ESP 上已签名的 `shimx64.efi`，避免写入未签名 `BOOTX64.EFI` 被固件拒绝。
- **Fedora / RHEL 系**：命令为 `grub2-install` / `grub2-mkconfig -o /boot/grub2/grub.cfg`，内核与 initramfs 为 `vmlinuz-*.x86_64` / `initramfs-*.img`。Fedora 34+ 官方不建议在 UEFI 下运行 `grub2-install`（会覆盖预签名二进制），因此 UEFI 模式优先复用 ESP 上已签名的 `EFI/fedora/shimx64.efi` + `grubx64.efi` 复制到 `EFI/BOOT/BOOTX64.EFI`，并在缺失时重建指向 `/boot/grub2/grub.cfg` 的 ESP stub；BIOS 模式仍用 `grub2-install --target=i386-pc`。
- **仅新增启动项**：读取目标 `/boot` 下的 `vmlinuz-*` 与对应 initramfs，按根分区与 `/boot` 分区的 UUID 生成 `search` + `linux` + `initrd` 菜单项；追加前备份为 `grub.cfg.boot-repair.bak.<时间戳>`，同一根分区 UUID 重复执行会提示已存在而不重复追加。注意：若宿主机以后重新运行 `grub-mkconfig`，直接追加到 `grub.cfg` 的条目会被覆盖，需要再执行一次本操作。

## 安全边界（首版）

- **目标系统支持 Arch / Manjaro、Ubuntu / Debian / Linux Mint 系与 Fedora / RHEL / CentOS / Rocky / AlmaLinux 系**；不支持 LUKS 解锁、Btrfs 子卷自动发现、LVM、软 RAID、systemd-boot、Windows BCD 修复。
- `install` 会覆盖 ESP 的 `EFI/BOOT/BOOTX64.EFI` 或目标磁盘 MBR / BIOS Boot Partition；`menu` 会重建 `grub.cfg`；`add` 只追加不覆盖（仍会先备份）。执行前均有确认提示。
- 可从任意 Linux 环境运行。修复**本机**时执行 `boot-repair --root / --allow-running --action menu|install|add`（或在图形界面确认选择本机分区）；修改本机引导失败可能导致无法启动，请务必先备份 ESP 与 GRUB 配置。修复**其它盘**时先挂载目标系统根分区再选择对应分区。BIOS 模式下若目标磁盘与当前系统同盘，会额外提示确认（覆盖 MBR 可能影响当前系统启动）。
- 操作前请用磁盘检查工具核对分区名称，并备份重要数据。

## 文件结构

公用代码位于根目录与 `lib/`，发行版专属代码分别位于 `arch/`、`debian/` 与 `fedora/`：

```
boot-repair.sh                  # 公用主程序：参数解析、自动提权、流程编排
boot-repair.desktop             # 公用桌面启动器（程序菜单入口，各原生包均安装）
lib/i18n.sh                     # 语言自动识别与翻译查找
lib/locale/en.sh                # 英语目录（兜底）
lib/locale/zh_CN.sh             # 简体中文目录
lib/locale/zh_TW.sh             # 繁体中文目录
lib/distro.sh                   # 目标发行版识别、平台适配器加载与统一分发
lib/gtk-panel.py                # 自绘 GTK3 主窗口（PyGObject）
lib/gtk-dialogs.py              # 统一 GTK3 辅助弹窗（信息/确认/输入/文件/列表/EFI 浏览/启动项编辑）
lib/ui-helper.sh                # gtk-dialogs.py 的 shell 封装，无 GUI 时回退终端
lib/partition-ui.sh             # 分区扫描、GTK3/CLI 选择、挂载与卸载管理
lib/ui-dialogs.sh               # 扫描其他系统 / 详细说明 / EFI 已有系统 按钮弹窗
lib/efi-scan.sh                 # 只读 EFI 分区启动项扫描器
lib/backup-restore.sh           # GRUB/EFI 便携备份与恢复（tar.gz + 原生 efibootmgr）
lib/efi-bootmgr.sh              # 原生 efibootmgr 顺序/默认/删除/超时暂存与固化
lib/efi-disable.sh              # 删除启动项时备份并禁用 EFI 分区中的对应引导文件
lib/efi-rebuild.sh              # 从 ISO 或实体机 EFI 目录重建丢失的 EFI 引导与 NVRAM 启动项
lib/grub-menu.sh                # GRUB 菜单读取、启动项详情与编辑、顺序/默认/超时暂存与固化
lib/esp-target.sh               # EFI 分区候选枚举与跨盘 GRUB 配置解析
lib/esp-entry-edit.sh           # GRUB 启动项详情与编辑（GTK3 / 终端）
lib/grub-common.sh              # ESP 探测、bios_grub 补齐、GRUB 安装、追加启动项
build.sh                        # 一键构建入口（自动识别宿主发行版）
install.sh                      # 便携 .tar.zst 包安装脚本（自动装依赖）
appimage/build-appimage.sh      # 离线可用 AppImage 打包脚本（AppDir + appimagetool）
arch/arch-distro.sh             # Arch/Manjaro 适配：pacman 提示、内核命名、grub-mkconfig
arch/PKGBUILD                   # Arch 包元数据
debian/debian-distro.sh         # Debian/Ubuntu 适配：apt 提示、内核命名、update-grub、Secure Boot shim
debian/build-deb.sh             # Debian/Ubuntu .deb 构建脚本
debian/control / debian/postinst # .deb 元数据与安装后刷新桌面数据库
fedora/fedora-distro.sh         # Fedora/RHEL 适配：dnf 提示、grub2-*、/boot/grub2、签名 shim 复用
fedora/universal-boot-repair.spec # RPM 元数据与自动依赖
fedora/build-rpm.sh             # Fedora/RHEL .rpm 构建脚本
docs/USER-GUIDE.md                # 英文用户指南（EFI 设置、手加 GRUB 项、Linux 下加 Windows 启动项）
docs/USER-GUIDE.zh-CN.md          # 简体中文用户指南
docs/ui-en.png                    # README 中的英文界面截图
docs/PITFALLS.zh-CN.md          # 本机与测试机踩坑记录
docs/ESP-CLEANUP.zh-CN.md       # EFI 分区占满时的安全清理方法
README.md
```

`lib/distro.sh` 按目标 `/etc/os-release` 判定家族后加载 `arch/arch-distro.sh`、`debian/debian-distro.sh` 或 `fedora/fedora-distro.sh`；三个适配文件都会装进所有原生包，因此任何宿主都能修复另一家族的目标系统。

## 后续计划

- 在真实 UEFI 与 BIOS + GPT 虚拟机上验证，并补充失败回滚说明
- `add` 操作同步写入 `/etc/grub.d/55_boot-repair`，避免宿主更新内核后追加条目被覆盖
- 评估 Windows 侧 BCD 修复器
- 视需求评估 Btrfs 子卷自动挂载与 systemd-boot

## 相关文档

- [用户指南](USER-GUIDE.zh-CN.md)（EFI 设置、手加 GRUB 项、从零在 Linux 下加入 Windows 启动项）
- [User Guide](USER-GUIDE.md)（英文用户指南）
- [English README](../README.md)（英文主说明）
- [本机与测试机踩坑记录](PITFALLS.zh-CN.md)
- [EFI 分区占满时的安全清理方法](ESP-CLEANUP.zh-CN.md)
