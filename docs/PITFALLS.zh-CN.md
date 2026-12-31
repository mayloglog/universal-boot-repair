# 本机与测试机踩坑记录

本文记录 `universal-boot-repair` 开发过程中，**本机（Windows + Git Bash）** 与 **Arch/Manjaro、Linux Mint（Ubuntu 系）、Fedora 测试机** 上真实遇到的问题、根因与规避方式。所有脚本统一 LF 行尾（见根目录 `.gitattributes`）。

> **脱敏约定**：下文示例统一按以下假设书写，请替换成你自己的环境：假设你的 Windows 工程目录为 `<你的工程目录>`（Git Bash 中为 `<你的MSYS工程目录>`），远程挂载路径为 `/mnt/D`（是否为共享文件夹请自行确认），测试机 IP 为 `<测试机IP>`、SSH 端口为 `<SSH端口>`、登录用户为 `<用户名>`、密码为 `<密码>`，图形会话为 `<DISPLAY>`、X cookie 在 `$HOME/.Xauthority`。

---

## 一、Windows / Git Bash 本机环境

### 1. `scp` 把 Windows 盘符路径（`盘符:/...`）的冒号解析成 `主机:路径`

**现象**：在 Git Bash 执行

```bash
scp -P <SSH端口> -r "<你的工程目录>" <用户名>@<测试机IP>:/mnt/D/
```

失败，尝试连接名为 `D` 的远程主机。

**根因**：Git Bash 自带的是 MSYS 版 OpenSSH（10.3p1），不像 Windows 原生 OpenSSH 那样对盘符做特判，看到冒号就按 `host:path` 解析。

**解决**：改用 MSYS 路径或直接进目录用相对路径，并加 `-O` 强制传统 SCP 协议：

```bash
scp -O -P <SSH端口> -r <你的MSYS工程目录> <用户名>@<测试机IP>:~/
# 或
cd <你的MSYS父目录> && scp -O -P <SSH端口> -r universal-boot-repair <用户名>@<测试机IP>:~/
```

### 2. 中文弯引号 `“ ”` 不是 shell 引号

**现象**：命令里把路径写成 `“<你的工程目录>/...”`，报 `No such file or directory`。

**根因**：bash 只认 ASCII 直引号 `"` / `'`；弯引号会作为路径中的真实字符。路径无空格时根本不需要引号。代码/命令里一律使用 ASCII 直引号。

### 3. `/mnt/D` 的写权限因机器而异

假设你的路径为 `/mnt/D`（虚拟机内挂载目录，未必映射回 Windows 的 D 盘）。不同测试机的挂载权限可能不同：

- Arch/Manjaro 测试机：`/mnt/D` 可能是 root 挂载的 NTFS，`<用户名>` 直接写会 `Permission denied` → 先传到 `~/`，再 `sudo cp` 到 `/mnt/D/`。
- Linux Mint 测试机：`/mnt/D` 可能是 `drwxrwxrwx`，普通用户可直接写。

**经验**：不要假设不同机器权限一致，先 `ls -ld /mnt/D` 再决定同步策略。

### 4. 非交互 SSH 密码输入：管道与 PTY 都不可靠

**现象**：`printf '<密码>\n' | ssh ...`、`ssh -tt`、`winpty ssh` 均被 `Permission denied (publickey,password)` 拒绝；但用户交互式输入密码可正常登录。

**根因**：`ssh` 从 `/dev/tty` 读密码，不读 stdin；Git Bash 下 `winpty` 的 PTY 传递也不稳定。

**解决**：用 `SSH_ASKPASS` 指向一个临时 `.cmd` 回显密码，并强制启用：

```bash
printf '@echo off\r\necho <密码>\r\n' > /tmp/ubr_askpass.cmd
export SSH_ASKPASS="$(cygpath -w /tmp/ubr_askpass.cmd)"
export SSH_ASKPASS_REQUIRE=force DISPLAY=:0
ssh -p <SSH端口> <用户名>@<测试机IP> '...'
scp -O -P <SSH端口> ...
```

用完务必 `rm -f /tmp/ubr_askpass.cmd`（含明文密码，不要提交、不要留在仓库里）。

### 5. Windows 下 `git push` 偶发 `schannel: server closed abruptly`

**现象**：推送时 TLS 连接被重置，或切 OpenSSL 后端报 `unexpected EOF`。

**解决**：在该仓库固定 HTTP/1.1：

```bash
git config http.version HTTP/1.1
```

### 6. 行尾 CRLF 导致脚本Syntax错误

**现象**：Windows 编辑后的 `.sh` 出现 `set -e\r`、`#!/bin/bash\r`，执行报奇怪语法错。

**解决**：仓库 `.gitattributes` 强制 `* text=auto eol=lf`，提交前用 `grep -l $'\r' <files>` 自检。

---

## 二、yad 图形界面（测试机实测）

### 7. yad 15+ 修改了 `--field` 语法，旧写法全部退化成字面标签

**现象**：截图里红框项目直接显示 `:CB:`、`:BTN:` 字样，下拉框和按钮都没渲染。

**根因**：Arch/Manjaro 测试机上的 yad 15.0-2 起，`--field` 由旧版

```bash
--field="标签:CB:默认值!选项1!选项2"
```

改为

```bash
--field="标签[:TYPE]"        # TYPE 如 CB / FBTN / LBL
```

且**下拉选项、按钮命令等初始值改为按字段顺序作为位置参数**传入。旧写法被当作普通标签 + 文本框。

**解决**：`lib/partition-ui.sh` 同时支持新旧两种语法：

- 通过 `_yad_syntax()` 判定新语法（优先按 `yad --help-form` 能力标记，辅以版本号），新语法用 `--field=LABEL:TYPE` + 位置参数；旧语法保留 `:VALUE` 形式。
- 注意 Ubuntu 系的 yad 7.x 也属于新语法，**不能只比较主版本号 `>= 15`**（见第 8 条）。

### 8. 不能靠主版本号判断 yad 语法

**现象**：Linux Mint 测试机提供 `yad 7.2`，若仅按 `major >= 15` 判断会误走旧语法。

**根因**：yad 上游版本从 0.50 跳到 7.x，再到 15.x；新语法在 7.x 已引入。

**解决**：优先解析 `yad --help-form` / `yad --help-all` 中的能力标记（如 `!TOOLTIP` / `LABEL[:TYPE]`），版本仅作兜底。

### 9. `--scroll` 与过大的 `--geometry` 会把按钮栏挤出屏幕

**现象**：加了 `--scroll` 后表单只显示两行；去掉后窗口高度超出 1280×800，底部「取消 / 覆盖修复 / 新增修复」三个按钮看不见。

**解决**：去掉 `--scroll`，让表单按内容自适应高度；同时压缩顶部功能说明与行内说明文案，把长说明拆到「查看详细说明」按钮弹窗中，确保按钮栏可见。可用 `Gdk.pixbuf_get_from_window` 在远程桌面截屏核对（见第 14 条）。

### 10. `ui-dialogs.sh` 缺少 `--lang` 参数解析，FBTN 按钮点击直接退出

**现象**：点「扫描其他系统」或「详细说明」没有反应。

**根因**：表单生成的按钮命令带 `--lang "$UBR_LANG"`，但 helper 的参数循环把未知选项当错误直接 `exit 1`。

**解决**：在 `ui-dialogs.sh` 增加 `--lang` 解析并透传给 `i18n.sh`；这类「只有点击才触发」的 helper 必须用真实点击/命令行调用验证，不能只做主脚本语法检查。

**补充（2026-12-30，AppImage / GTK 面板）**：`partition-ui.sh` 生成的 `cmd_help` / `cmd_scan` / `cmd_efi` 硬编码 `--ui yad`，而无 yad 的宿主会走 `gtk-panel.py`（python3-gi），点击后 `ui-dialogs.sh` 执行 `yad ... 2>/dev/null || true` 静默失败。现改为 `--ui auto`，并在 `ui-dialogs.sh` 增加 `yad → zenity → python3-gi(GTK3) → cli` 自动回退（含 GTK 文本弹窗）。实测在 Manjaro（无 yad/zenity）上点「查看详细说明」能弹出中文说明窗口。

### 11. 扫描状态文件按 UID 区分

**现象**：`ui-dialogs.sh --scan` 写 `/tmp/boot-repair-scan-<普通用户UID>.state`，而提权后的主程序按 `/tmp/boot-repair-scan-0.state` 读取，扫描结果丢失。

**根因**：主程序通过 `sudo`/`pkexec` 提权后以 root（UID 0）启动 yad，按钮命令同样以 root 运行；手动用普通用户直接跑 helper 测试时会写到另一个文件。

**解决**：主程序导出 `UBR_SCAN_STATE`，helper 优先使用该环境变量；两者在同一提权会话中 UID 一致。调试时不要混用「普通用户跑 helper」与「提权跑主程序」的结果。

---

## 三、脚本与提权逻辑

### 12. 自动提权后命令行参数丢失

**现象**：普通用户执行 `boot-repair --root / --dry-run`，提权后 `--root`/`--dry-run` 全没了。

**根因**：提权发生在参数解析循环**之后**，`shift` 已经清空 `$@`，`exec sudo "$0" "$@"` 传的是空参数。

**解决**：进入解析前先保存 `ORIG_ARGS=("$@")`，提权时用 `exec sudo ... "$0" "${ORIG_ARGS[@]}"`。

### 13. 缺少闭合 `}` 的嵌套函数不会被 `bash -n` 发现

**现象**：`install_grub_bios()` 少一个 `}`，导致后面的 `rebuild_grub_menu()` 被定义在它内部，顶层调用报 `command not found`；而 `bash -n` 全部通过。

**根因**：bash 语法上「函数体内定义函数」完全合法，只有运行时才暴露。

**解决**：增加函数可见性检查（例如 `declare -F rebuild_grub_menu`），不能只依赖 `bash -n`。

### 14. SSH 会话没有 `LANG`，界面语言回退成英文

**现象**：测试机桌面是中文，但 SSH 里运行 `boot-repair` 显示英文。

**根因**：非登录 SSH 会话的 `LANG` 常为空；`i18n.sh` 按 `BOOT_REPAIR_LANG > LANGUAGE > LC_ALL > LC_MESSAGES > LANG > locale` 识别，全空则回退 `en`。

**解决**：测试时加 `boot-repair --lang zh_CN` 或 `LANG=zh_CN.UTF-8 boot-repair`；桌面直接启动时会自动跟随系统语言。自动提权时 `env BOOT_REPAIR_LANG=$UBR_LANG` 会透传已识别语言，避免 `sudo`/`pkexec` 重置。

### 15. `pkexec` 会重置图形环境变量

**现象**：图形会话下点提权后 yad 弹不出来或中文乱码。

**根因**：`pkexec` 清理 `DISPLAY`、`XAUTHORITY`、`DBUS_SESSION_BUS_ADDRESS` 等环境变量。

**解决**：提权时显式用 `env` 透传 `BOOT_REPAIR_LANG`、`DISPLAY`、`XAUTHORITY`、`DBUS_SESSION_BUS_ADDRESS`。

---

## 四、GRUB / 分区修复

### 16. 不要把 ESP 写死在 `/boot/efi`

**现象**：用户手动分区时把 FAT32 ESP 直接挂到 `/boot`，脚本报 `/boot/efi not mounted`。

**解决**：`esp_chroot_dir()` 用 `findmnt -n -o FSTYPE` 依次探测 `/boot/efi`、`/boot`，命中 `vfat|fat*|msdos` 即为 ESP；`--efi-directory` 使用探测到的路径。

### 17. BIOS + GPT 缺 `bios_grub` 时 `grub-install` 拒绝用 blocklists

**现象**：`will not proceed with blocklists`。

**解决**：`ensure_bios_grub()` 用 `parted -m -s <disk> unit s print free` 取首分区前空闲区，`mkpart primary <start>s <end>s` + `set <n> bios_grub on` + `partprobe`；会修改分区表，执行前必须确认。

### 18. `GRUB_DISABLE_OS_PROBER` 默认 true，且不应永久改动配置

**现象**：新版 GRUB 默认禁用 `os-prober`，扫不到 Windows / 其他 Linux；直接改 `/etc/default/grub` 又会留下永久副作用。

**解决**：在 `rebuild_grub_menu()` 中仅本次 `grub-mkconfig`/`update-grub` 期间临时把 `GRUB_DISABLE_OS_PROBER=false` 写入 `/etc/default/grub`，`trap restore EXIT` 恢复备份。

### 19. Ubuntu 系的 GRUB 与 Arch 不完全一样

**差异**：

| 环节 | Arch / Manjaro | Ubuntu / Debian / Linux Mint |
|---|---|---|
| `arch-chroot` | 默认可用 | 不存在，需 `chroot` + bind mount `/dev /proc /sys /run` |
| 重建菜单 | `grub-mkconfig -o /boot/grub/grub.cfg` | 优先 `update-grub`（`grub2-common` 提供）， fallback `grub-mkconfig` |
| 内核与 initrd | `vmlinuz-linux` / `initramfs-linux.img` | `vmlinuz-<ver>-generic` / `initrd.img-<ver>-generic` |
| 缺包提示 | `pacman -S grub`、`pacman -S os-prober` | `apt install grub-common grub2-common`、`apt install os-prober` |
| Secure Boot | 通常关闭 | 默认可能开启，未签名 `BOOTX64.EFI` 会被固件拒绝；需优先使用已签名 shim |

**解决**：新增 `lib/distro.sh` 按目标 `/etc/os-release` 识别发行版家族，统一封装菜单重建命令与缺包提示；UEFI 安装时检测 Secure Boot 并尽量复用 ESP 上的已签名 shim。

### 20. `add` 操作必须幂等且备份原菜单

**现象**：反复点击「新增修复」会追加重复启动项；直接追加到 `grub.cfg` 若格式出错会导致菜单丢失。

**解决**：追加块前后加 `# >>> boot-repair:root=<UUID>` 标记，命中即返回码 2 拒绝重复；追加前 `cp -a` 备份为 `grub.cfg.boot-repair.bak.<时间戳>`；已有菜单行逐字节不变。注意宿主若重新运行 `grub-mkconfig`/`update-grub`，直接追加的条目会被覆盖，需再执行一次。

### 21. 运行系统保护

**解决**：`guard_running_system()` 拒绝选择当前运行系统 `/`、`/boot`、`/boot/efi` 对应的设备；BIOS 模式若目标磁盘与当前系统同盘，写 MBR 前再要求一次确认。避免「修自己」导致当前主机无法启动。

---

## 五、远程桌面验证技巧

### 22. 用 Gdk 截取远程 X11 屏幕核对 GUI

部分测试机的图形会话没有 `scrot`/`import`，但 `python3-gi` 可用（假设你的路径为 `/tmp/ubr_form.png`）：

```bash
export DISPLAY=<DISPLAY> XAUTHORITY="$HOME/.Xauthority"
python3 - <<'PY'
import gi
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk
d = Gdk.Display.get_default()
w = d.get_default_screen().get_root_window()
x, y, width, height = w.get_geometry()
pix = Gdk.pixbuf_get_from_window(w, 0, 0, width, height)
pix.savev("/tmp/ubr_form.png", "png", [], [])
PY
```

再用 `scp -O -P <SSH端口> <用户名>@<测试机IP>:/tmp/ubr_form.png /tmp/` 取回本地查看。图形会话编号因机器而异，X cookie 属于登录用户 `<用户名>`，请以实际 `DISPLAY` 与 `XAUTHORITY` 为准。

- **从程序菜单启动后窗口一闪而过（pkexec 丢失 XAUTHORITY）**：Linux Mint 测试机点击 .desktop 后 `journalctl` 显示 `pkexec` 已成功执行 `/usr/bin/env BOOT_REPAIR_LANG=zh_CN DISPLAY=<DISPLAY> DBUS_SESSION_BUS_ADDRESS=... /usr/bin/boot-repair`，但 root 下 `yad` 报 `Authorization required, but no authorization protocol specified` 并立刻退出。原因是图形会话的 `XAUTHORITY` 为空，X cookie 在 `/home/<用户名>/.Xauthority`（0600）；`pkexec` 把 HOME 重置为 `/root`，root 找不到 cookie 就无法打开图形会话。修复：提权前若 `XAUTHORITY` 为空但 `$HOME/.Xauthority` 存在，显式把它加入 `ELEV_ENV`（通过 `env` 命令行参数传递，不受 pkexec 环境白名单清理影响）。修复后 root 实测 `yad --info` 与完整表单均正常弹出。排查命令：`echo <密码> | sudo -S -p "" env DISPLAY=<DISPLAY> XAUTHORITY=/home/<用户名>/.Xauthority DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/<UID>/bus timeout 5 yad --info --text=TEST`（退出码 124 表示窗口正常等待）。
- **Fedora 45 测试机适配现场核查**：`grub2-tools` 提供 `/usr/bin/grub2-install` 与 `/usr/bin/grub2-mkconfig`，菜单在 `/boot/grub2/grub.cfg`（0600，普通用户 `ls` 看不到，需 sudo）；`/etc/grub2.cfg` 与 `/etc/grub2-efi.cfg` 都是指向 `../boot/grub2/grub.cfg` 的软链。内核 `vmlinuz-7.3.11-300.fc45.x86_64`，initramfs `initramfs-7.3.11-300.fc45.x86_64.img`（dracut 命名，不是 Debian 的 `initrd.img-*`）。ESP 挂 `/boot/efi`（vfat），`/boot/efi/EFI/fedora/` 下有 `shimx64.efi`、`grubx64.efi`、`mmx64.efi` 与 159 字节的 `grub.cfg` stub；`/boot/efi/EFI/BOOT/BOOTX64.EFI` 与 `shimx64.efi` 同为 1036008 字节。Fedora 34+ 官方不建议 UEFI 下运行 `grub2-install`（会覆盖预签名二进制），因此适配器优先复制已签名 shim/grubx64.efi 到 `EFI/BOOT/`。测试机初始 `ssh` 报 `Connection closed by ... port <SSH端口>`（socket 连通但无 SSH banner），原因是虚拟机内 `sshd` 尚未启动；启动后 banner 为 `SSH-2.0-OpenSSH_10.6`，用户 `<用户名>`（wheel 组）密码 `<密码>` 可登录。

- **RPM `%prep` 报 `cd: universal-boot-repair-0.1.0: No such file or directory`**：`%setup -q` 默认会进入顶层目录 `%{name}-%{version}`，而 `fedora/build-rpm.sh` 原先直接 `tar -czf ... .` 打包，tar 内只有 `./...` 没有顶层目录。修复：先在临时 `BUILD/${PKG}-${VER}` 目录暂存源码，再 `tar -czf ... -C "$WORK/BUILD" "${PKG}-${VER}"`。
- **Fedora Cinnamon 提权后 yad 打不开图形会话（xhost localuser 授权）**：Fedora 45 的 X 会话没有 `/home/<用户名>/.Xauthority`（`xauth list` 报文件不存在），`xhost` 输出仅 `SI:localuser:<用户名>`，所以前述 `XAUTHORITY` 透传在 Fedora 上无效，root 下 `yad` 仍报 `Authorization required, but no authorization protocol specified`。修复：提权前（普通用户上下文）若 `DISPLAY` 非空且 `xhost` 存在，检查并按需执行 `xhost +SI:localuser:root`，然后再 `pkexec`/`sudo`。实测执行后 `wmctrl -l` 出现「通用启动修复器 · 分区选择与修复」窗口，截图确认中文表单完整；截图工具为 `import -window root`（Fedora 自带 ImageMagick），超时需包一层 `timeout` 避免阻塞。

## 三、自绘 GTK3 面板（红框位置 UEFI/GRUB 切换）

- **yad `--plug` 左栏内无法放置按钮（改自绘 GTK3 面板）**：Linux Mint 测试机 `yad 7.2` 下 `--paned`/`--plug` 的左栏 `--list` 插件不渲染 `--button` 或内嵌 `--notebook`，因此无法把「UEFI / GRUB」切换放在左栏顶部红框位置。查阅本地 `yad/src/paned.c` 可知主窗口用 `GtkSocket` + SysV 共享内存（`get_tabs(options.common_data.key, TRUE)`，由 `_YAD_PLUG_KEY` 关联左右 plug 的 XID）吞入子进程窗口，左栏内控件完全由 plug 自身绘制，yad 不会给 plug 追加按钮。解决：新增 `lib/gtk-panel.py`（PyGObject / GTK3）自绘整个主窗口，左栏顶部直接放 UEFI/GRUB 切换按钮，底部左侧放缩小后的 BOOTICE 工具栏，右侧保留修复表单；无 `python3-gi` 时自动降级原 `yad --paned` 表单。
- **PyGObject GTK3 实测踩坑**：
  1. 必须先 `gi.require_version("Gdk", "3.0")` 再导入 `Gdk`，否则 Ubuntu 22.04 上报 `Requiring namespace 'Gdk' version '3.0', but '4.0' is already loaded`；
  2. `Gtk.Window` 调整初始尺寸方法是 `set_default_size()`，不是 `default_size()`；
  3. `Gtk.ToggleButton` 隐藏单选圆点是属性 `set_property("draw-indicator", False)`，没有 `set_draw_indicator()` 方法；
  4. 语言包里的 `efi_bm_ok` / `efi_bm_commit_ok` 等消息含字面 `\\n`，读取配置时统一把 `\\n` 还原为真实换行，否则弹窗显示字面反斜杠 n；
  5. Bash 向 Python 传配置使用 NUL 分隔的 `key\0value\0` 文件，避免 i18n 文本中的引号、换行与 `|` 破坏转义；表单输出仍用 `|` 分隔、退出码 10/11/1，与 yad 路径共用 `_parse_selection_output()`。

## 四、GRUB 视图的工具栏操作（0.1.0-15）

- **`i18n.sh` 的 `tr()` 翻译函数会遮蔽系统 `/usr/bin/tr`**：`grub-menu.sh` source `i18n.sh` 后直接写 `tr -d '"'` 或 `tr "$UNIT" ','` 会调用翻译函数，把 `-d` 当成消息键，导致 `/etc/default/grub` 的 `GRUB_DEFAULT` / `GRUB_TIMEOUT` 解析成 `-d`、暂存顺序消息输出控制字符 `\x1f`。修复：需要调用外部 `tr` 时一律写 `command tr`；分隔标题列表优先用 `IFS=$'\x1f'; read -r -a` 与 `IFS=,; printf '%s' "${arr[*]}"`，连 `command tr` 都不必用。
- **GRUB 菜单顺序与默认项不能用数字索引跟踪**：`update-grub` 重建后菜单项数量与索引都可能变化，所以 `grub-menu.sh` 以菜单标题作为 `ORDER` / `DEFAULT` 的稳定标识，固化时先写 `/etc/default/grub`（`GRUB_DEFAULT`、`GRUB_TIMEOUT`）→ 调原生 `update-grub` / `grub2-mkconfig` → 重排生成的 `grub.cfg` 顶层 `menuentry`/`submenu` 块并把 `set default="N"` 修正为新索引。`awk` 解析块时按引号外的 `{` / `}` 计数，且把单层顶层 `if [ ... ]; then` / `fi` 包裹一并作为移动单元，避免把 30_os-prober 的 Windows 条目移出 EFI 条件。`update_grub_defaults` 中仅更新指定字段，未传值时要 `else print` 保留原行，否则会把 `GRUB_DEFAULT` / `GRUB_TIMEOUT` 行删掉。
- **固化状态持久化到 `/etc/boot-repair-grub.state`**：即使暂存已清空，再次点击「更新 GRUB/EFI」仍会按已固化状态重排 `grub.cfg`，避免一次普通 `update-grub` 把顺序打乱；用户手改 `/etc/default/grub` 后如不再需要该状态可删除此文件。

## 五、跨盘 EFI 分区编辑与 GRUB 启动项详情（0.1.0-16）

- **ESP 上的 `grub.cfg` 多数只是跳转存根**：Ubuntu/Debian/Fedora 的 `/boot/efi/EFI/<vendor>/grub.cfg` 通常只有 `search.fs_uuid <UUID> root`、`set prefix=($root)'/boot/grub'`、`configfile $prefix/grub.cfg` 三行，真正菜单在目标根分区 `/boot/grub/grub.cfg`。`lib/esp-target.sh` 的 `esp_resolve_grub` 先检查 ESP 上是否有真实 `menuentry`/`submenu`；没有则提取 UUID、用 `blkid -U` 找到目标根分区并临时挂载，再解析 `prefix` 定位真实 `grub.cfg`。当目标没有 `/etc/default/grub` 时，`GRUB_DEFAULTS` 必须保持为空，否则会回落到本机 `/etc/default/grub` 并误改本机超时与默认项；此时默认/超时直接写入目标 `grub.cfg` 的 `set default="N"` / `set timeout=N`。
- **临时挂载路径不能作为跨次调用的配置标识**：`detail` 与 `edit-entry` 分属两次进程调用，每次都会新建 `/tmp/boot-repair-esp.XXXXXX` 挂载点，所以 `CONFIG` 绝对路径必然不匹配。详情输出同时给出相对目标根/ESP 的 `CFG_REL`，保存时按 `CFG_REL` 校验目标一致，避免误写其它文件。
- **NUL 分隔配置不要经由 bash 命令替换**：`raw="$(<"$file")"` 会丢弃 NUL 字节并报「忽略输入中的 null 字节」，必须用 `while IFS= read -r -d '' key && IFS= read -r -d '' val; do ... done < "$file"` 直接读文件描述符。
- **编辑 `menuentry` 时保留原有语句顺序**：`linux`/`initrd` 必须留在原位置（Ubuntu 的 `search --set=root` 在 `linux` 之前，挪到块首会导致内核路径解析失败）。`detail` 记录 `LINUX_POS` / `INITRD_POS` 与 `INDENT`，`edit-entry` 按原位置重建块体，只改动用户编辑的字段，差异最小；写前自动备份 `.ubr-bak`。
- **GTK 下拉列表与设备列表长度必须一致**：`_unit_join "" dev1 dev2` 会产生前导 `\x1f`，Python 侧 `get_list()` 过滤空项后设备数组比标签数组少一项，导致「恢复本机」选项错位选中第一块 ESP。用 `"-"` 作为复位哨兵，Python 侧把 `"-"` 视作恢复本机。

## 六、移除覆盖修复与暂存删除启动项（0.1.0-17）

- **移除高风险「覆盖修复」按钮**：GUI 底部只保留「新增修复（选择 EFI）」与「取消」，重装引导器/重建菜单仅保留命令行 `--action install|menu`。GTK 面板与 yad 降级路径同步去掉退出码 10，三语 `inline_action2` 同步说明。
- **删除必须走「暂存 → 固化」**：UEFI 视图 `stage-delete` 把 `BootXXXX` 写入 `/tmp/boot-repair-bm-$UID.state` 的 `DELETE=` 字段，列表第 5 列输出 `pending_delete(0|1)`，GTK 面板以删除线 +「待删除」显示；`commit` 时先用原生 `efibootmgr -b <编号> -B` 删除 NVRAM 项，再用 `efibootmgr -o` 写入过滤后的 BootOrder，并拒绝删空所有启动项。GRUB 视图 `stage-delete` 把标题以 `\x1f` 分隔写入 `DELETE=`，`list-tsv` 第 3 列输出删除标记；`commit` 先调用 `update-grub` 重建，再从 `EFFECTIVE_TITLES` 中排除已删标题后重排 `grub.cfg`（顶层 `menuentry`/`submenu` 块自然被移除），并把 `set default="N"` / `GRUB_DEFAULT` 修正为剩余项中的索引，删除标题也在 `SAVED_STATE` 中保留以防下次 `update-grub` 复活 os-prober 条目。
- **禁止按哈希或整目录推断删除（多系统误删事故）**：早期 `efi-disable.sh` 先把 `EFI/<DIR>` 整目录加入删除清单，再用 SHA-256 匹配 `EFI/BOOT/{bootx64,fbx64,mmx64}.efi`。不同 Linux 发行版常共用同一份上游 shim/GRUB 二进制，一旦 `EFI/BOOT/bootx64.efi` 与目标文件哈希相同，就会把另一个系统的通用 fallback 引导连带删掉；若待删项本身指向 `EFI/BOOT/...`，整目录清空更会直接毁掉 Linux 启动。现已改为：只删除 NVRAM Device Path 精确指向的 `.efi` 及其同目录专属配套文件；`EFI/BOOT` 绝不连带扫描；并建立「仍被其它 NVRAM 启动项引用的 ESP 文件」保护集，命中即跳过。
- **EFI 丢失后的重建**：`efi-rebuild.sh` 支持从 LiveCD/安装 ISO（`--source iso`）或实体机 EFI 目录/备份（`--source efi`）提取引导文件，写入目标 ESP 的 `EFI/<label>/`、安装 `EFI/BOOT/BOOTX64.EFI` 通用引导（原文件先存 `.ubr-bak-*`）、用 `efibootmgr -c` 重建 NVRAM 项；可选 `--root` 在挂载目标 Linux 根分区后 chroot 重装 GRUB。GUI 中底部工具栏「重建 EFI」按钮提供来源类型、来源路径、目标 ESP、启动项名称与可选根目录的对话框。
- **固件可能自动重建已删除项**：部分主板每次 POST 都会扫描 ESP 中的 `EFI/<厂商>/*.efi` 与 `EFI/BOOT/bootx64.efi` 并重建 NVRAM 启动项，仅 `efibootmgr -B` 会在重启后复活。因此 UEFI 视图存在待删除项时，点击「更新 GRUB/EFI」会弹出备份目录选择对话框（可勾选关闭，仅删 NVRAM）；确认后 `efi-disable.sh` 按 `HD(...,GPT,<PARTUUID>,...)/\EFI\...` 定位 ESP，将精确指向的 `.efi` 及同目录专属配套文件复制到用户所选目录的 `universal-boot-repair/efi-disabled/<时间戳>/` 并逐个 SHA-256 校验，全部通过后才从 ESP 删除，最后再执行 `efibootmgr -B`。备份目录必须位于 ESP 之外且空间充足，失败时回滚且不动 ESP 原文件。
- **取消必须清理暂存文件**：「需要点击更新GRUB/EFI才生效，点击取消即可恢复」不仅指删除确认对话框的「取消」，也包括主窗口「取消」、关闭窗口与 Esc。GTK 面板为这三个入口统一调用 `efi-bootmgr.sh discard` 与 `grub-menu.sh discard` 删除暂存状态文件；yad 降级路径在退出码 1 时调用 `_bm_discard`。
- **其它暂存操作不能覆盖 `DELETE=`**：`stage-move` / `stage-default` / `stage-timeout` 保存状态时必须把当前 `PENDING_DELETE` 一并传回 `_state_save` / `_pending_save`，否则先删后移会把删除标记清掉。

## 七、GRUB/EFI 备份与恢复（0.1.0-18）

- **备份内容要覆盖固件与文件两侧**：`lib/backup-restore.sh` 生成便携 `.tar.gz`，包含 `manifest`（TARGET / ESP_DEV / ESP_PARTUUID / 配置相对路径）、`efi-nvram.txt`（`efibootmgr -v` 原始快照）、`efi-info.txt`（BootOrder / Timeout）、`efi-files/EFI/`（ESP 引导文件）与 `grub-files/`（按绝对路径去前导 `/` 存放的 `/etc/default/grub`、`grub.cfg`、`grubenv`、固化状态）。备份使用只读挂载并排除 `*.ubr-bak`，不修改现有文件。
- **`set -euo pipefail` 下统计文件数会静默退出**：`n_grub="$(find ... | wc -l | command tr -d ' ')"` 在目录不存在时 `find` 返回 1，`pipefail` 使命令替换赋值为 1，触发 `set -e` 直接跳到 EXIT trap，表现为 `inspect` 无输出且退出码 1。改为从 `tar -tzf` 列表统计并加 `|| true`。
- **PARTUUID 反查要区分整盘、分区号与分区设备**：`_disk_part_of_partuuid` 需同时输出 `<整盘> <分区号> <分区设备>`，否则恢复时用 `read -r dev _` 会拿到整盘 `/dev/nvme0n1` 并尝试挂载整盘报「无法以读写方式挂载」；而 `read -r disk partnum` 会把第三个字段并入 `partnum`。恢复 NVRAM 时必须 `read -r disk partnum _`，并用 `-c -b <编号> -d <整盘> -p <分区号> -L <标题> -l /EFI/...` 调原生 `efibootmgr`。
- **恢复不要调用 `update-grub`**：直接写回 `grub.cfg` 后若触发菜单重建，还原内容会被模板覆盖；现有文件先另存 `.ubr-bak`，EFI 文件仅在与备份内容不同时才创建 `.ubr-bak`，避免占满 FAT32 ESP。恢复固件项时按 `^BootXXXX\*?[[:space:]]` 判断当前是否已存在，缺失的 `HD(...,GPT,<PARTUUID>,...)/\EFI\...` 项才自动重建，BBS/PciRoot 项给出跳过提示；最后用原生 `efibootmgr -o` / `-t` 恢复顺序与超时。

## 八、统一 GTK3 后端（0.1.0-18）

- **混合后端的隐性成本**：`yad` 7.x/15.x `--field` 语法变化、`!` 分隔符清洗、`FBTN` 命令拼接以及按钮命令硬编码 `--ui yad` 曾导致「查看详细说明」静默失效。主界面已是 PyGObject/GTK3，只要 GUI 能打开就必然具备 `python3-gi + gtk3`，再为辅助弹窗依赖 `yad`/`zenity` 纯属多余的第二种 GUI 依赖。
- **迁移方案**：新增 `lib/gtk-dialogs.py` 统一提供 info/error/confirm/entry/file/list/efi-browser/entry-edit 弹窗，参数走 argv、结构化行走 stdin（避免 shell 转义与命令行长度问题）；`lib/ui-helper.sh` 做 shell 封装并在无 `DISPLAY`/`python3-gi` 时返回 2 让调用方走终端分支。删除 `partition-ui.sh` 中 `_select_yad`/`_select_zenity` 及约 530 行 yad 专用辅助代码，全部打包脚本补装 `gtk-dialogs.py`，依赖从 `python3-gi + (yad|zenity)` 收敛为 `python3-gi + gtk3`。
- **兼容与底线**：`--ui yad|zenity` 作为旧别名映射到 `gtk` 不报错；`--ui cli` 与无 GUI 时的终端分支完整保留。`gtk-dialogs.py` 的 `entry-edit` 用 `\x1f` 分隔 4 个字段并把 extra 中的换行转义为字面 `\n`，避免多行 GRUB 菜单语句破坏行协议。

## 九、UEFI 删除防护、EFI 重建与 LiveCD 实战（0.2.0）

### 删除与备份

- **「删除后重启又出现」不是软件失效，而是固件重扫 ESP**：测试机上 `efibootmgr -b 0003 -B` 执行成功，重开软件也看不到该条目，但重启后固件扫描 ESP 的 `EFI/ubuntu/shimx64.efi` 与 `EFI/BOOT/bootx64.efi`（两者 SHA-256 一致）并依据目录名重新注册 `Boot0003* ubuntu`。注意条目名可能来自目录名而非 `BOOTX64.CSV`（CSV 写 `Ubuntu`，固件重建为 `ubuntu`），因此改写 CSV 不可靠。所有 `Boot####` efivar 时间戳同为开机瞬间，可作为「固件整体重建」的判据。
- **改动 BOOTX64.CSV 不能根治**：CSV 只供部分 EDK2 启动项发现机制读取，清空通常也只是退化为按文件名建条目；真正可靠的做法是让固件扫不到可执行文件。
- **备份位置由用户选择且必须在 ESP 之外**：同 FAT32 内 `mv` 只改目录项、零额外空间；跨文件系统备份会复制内容，需先 `df` 预检空间。流程必须是「复制到用户所选目录 → 逐个 SHA-256 校验 → 全部通过后才删 ESP 原文件」，任一步失败回滚，ESP 保持不动。Live USB 下 `/var/lib` 重启即丢，所以不硬编码系统盘路径，改为 GTK 目录选择对话框（含「浏览…」文件夹选择器），默认定位到当前用户家目录；取消对话框则整个提交不执行。
- **切勿按哈希或整目录推断删除（生产事故）**：`efi-disable.sh` 早期版本的两个致命假设——① 按 `EFI/<DIR>` 整目录删除；② 用 SHA-256 猜测 `EFI/BOOT/{bootx64,fbx64,mmx64}.efi`——在「另一台机器」上把正常 Linux EFI 整个删掉，导致开机直进 Windows。多发行版常共用同一份上游 shim/GRUB 二进制，哈希相同即误伤；若目标启动项本身指向 `EFI/BOOT/...` 更会清空该目录。现改为只删 NVRAM Device Path 精确指向的 `.efi` 与同目录专属配套文件，绝不扫描 `EFI/BOOT`，并建立「其它 NVRAM 启动项仍引用的文件」保护集，命中即跳过并提示 `efi_disable_protected`。
- **NVRAM 删除必须走暂存提交，且跨盘 ESP 不碰本机 NVRAM**：`stage-delete` 仅写 `/tmp/boot-repair-bm-$UID.state`，点击「更新 GRUB/EFI」才调 `efi-bootmgr.sh commit [--backup-dir DIR]` 执行 `efi-disable.sh` + `efibootmgr -B`。在 GRUB 视图编辑另一块盘的 ESP 时跳过本机 NVRAM 提交，避免把 UEFI 视图的待删项误执行；`efi-disable.sh` 在 `efibootmgr -B` 之前执行，失败则中止删除。
- **PARTUUID 反查不能只认 `blkid -U`**：Device Path 里是 GPT PARTUUID（`HD(...,GPT,<PARTUUID>,...)`），部分环境 `blkid -U` 查不到，需回退 `/dev/disk/by-partuuid/<PARTUUID>` 再 `findmnt` 获取挂载点，必要时只读探测后临时挂载 ESP。

### 开机菜单与隐藏开关

- **「GRUB 有 Windows 项但开机没有选择界面」**：`/etc/default/grub` 里 `GRUB_TIMEOUT_STYLE=hidden` 会把菜单隐藏。新增 `grub-menu.sh current-hidden` 与 `stage-hidden 0|1`，GUI 的 GRUB 视图上方提供「隐藏 GRUB 菜单」开关；设为显示菜单时同时保证 `GRUB_TIMEOUT > 0`，否则超时为 0 仍然一闪而过。

### EFI 重建

- **`lsblk` 分区号列名是 `PARTN`，不是 `PARTNUM`**：`efi-rebuild.sh create_nvram` 写成 `lsblk -no PARTNUM` 会返回空值，在调用 `efibootmgr -c` 前就 `fail`，表现为「安装成功但 UEFI 列表没有新增项」。正确取法：`disk="$(lsblk -no PKNAME "$ESP_DEV" | head -n1)"`、`part="$(lsblk -no PARTN "$ESP_DEV" | head -n1)"`。同时不要让 `efibootmgr` 的错误输出被 `>/dev/null 2>&1` 全吞掉，否则排查只能靠猜。
- **目录来源分支别忘了初始化 `TMP_WORK`**：`prepare_efi` 仅在 ISO/块设备分支 `mktemp -d`，`--source efi` 直接传目录时会把暂存路径拼成 `/stage`，应先统一 `TMP_WORK="$(mktemp -d)"`。
- **重建只增不删**：`efi-rebuild.sh` 把来源引导文件复制到目标 ESP 的 `EFI/<label>/`，安装 `EFI/BOOT/BOOTX64.EFI`（原文件先备份 `.ubr-bak-*`），逐个 SHA-256 校验，`efibootmgr -c` 创建 NVRAM 项；可选 `--root` 挂载目标 Linux 根分区后 chroot 重装 GRUB。全流程不删除 ESP 上已有文件，避免二次事故。

### GUI 与 LiveCD 适配

- **对话框标签全空白是 `_kv` 漏导出**：`partition-ui.sh` 负责把三语 `tr` 结果以 NUL 分隔的 `key\0value\0` 传给 `gtk-panel.py`。新增「重建 EFI」对话框时只导出了 `btn_rebuild_efi`，漏掉 15 个 `efi_rebuild_*` 与 2 个 `efi_bm_*` 键，界面标签全部为空。所有 `self.cfg.get(key, default)` 都应给兜底文案，并用脚本定期核对 `cfg.get` 键集 ⊆ `_kv` 键集 ⊆ 三语 `UBR_MSG` 键集。
- **LiveCD 下默认 ESP 被 U 盘小 FAT 分区抢走**：按「第一个 vfat 分区」挑目标会选到 Ventoy U 盘的 `VTOYEFI`（32M），导致 GRUB 视图读不到 `/dev/nvme0n1p1` 上完好的 `/grub/grub.cfg`。`_default_efi_dev()` 改为优先挂载在 `/boot/efi` 或 PARTLABEL 为 `EFI system partition` 的真实 ESP；并把 `esp_dev` 初始传给面板、调用 `grub-menu.sh` 时显式传 `UBR_ESP_DEV`，读取失败时显示明确错误而不是静默空白。
- **重建来源应优先 LiveCD / 宿主机 EFI，ISO 垫底**：`efi-rebuild.sh sources` 顺序为 LiveCD/宿主 EFI → 挂载介质 EFI → 本软件备份 → 其它 FAT 分区 → ISO，并去重；GUI 默认来源类型选「实体机 EFI」并自动填入首个候选，另给候选下拉一键切换。各目录 `find` 必须包 `timeout`（实测备份深扫在 exfat/NTFS 挂载上超过 60 秒卡死弹窗，限 1 秒后即时返回）。
- **Windows 侧追加翻译文案会带入 CRLF**：三语 locale 文件用 Python 追加时若未指定 `newline='\n'`，会写成 `\r\n`，导致 `i18n.sh` 的 `tr()` 解析出带 `\r` 的消息键、按钮文案异常。追加后统一规范为 LF 并 `bash -n lib/locale/*.sh` 检查。
- **远程桌面运行图形程序要用登录用户**：LiveCD 的 X 会话属于 `liveuser`，以 root 直接启动 AppImage 无法复用其桌面环境与 `XAUTHORITY`；同步文件到 `/home/liveuser/桌面/` 后 `chown liveuser:liveuser` 并由用户在桌面会话启动。
- **重建 EFI 时误选 ISO 会把 16MB `EFI/linux/BOOTX64.EFI` 塞进 100MB ESP**：叠加重复的 `initramfs-7.3-x86_64.img`（与 `initramfs-linux.img` 哈希相同）后 ESP 直接 100% 占满、`df` 仅剩 2K，后续内核更新或备份都会失败。清理前先按 `efibootmgr -v` 确认 NVRAM 引用、按 `grub.cfg` 的 `linux`/`initrd` 行确认实际使用的内核，再把待删文件复制到 ESP 之外并 SHA-256 校验，最后删除；本次实测释放 26MB（100M 满 → 74M/26M 可用），完整步骤见 [EFI 分区清理方法](ESP-CLEANUP.zh-CN.md)。根治方式是扩容 ESP 至 300MB 以上并让 mkinitcpio preset 不生成重复 initramfs。
