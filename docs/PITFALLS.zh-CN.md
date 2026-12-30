# 本机与测试机踩坑记录

本文记录 `universal-boot-repair` 开发过程中，**本机（Windows + Git Bash）** 与 **2221（Arch/Manjaro）/ 22（Linux Mint 27，Ubuntu 系）测试机** 上真实遇到的问题、根因与规避方式。所有脚本统一 LF 行尾（见根目录 `.gitattributes`）。

---

## 一、Windows / Git Bash 本机环境

### 1. `scp` 把 `D:/...` 的冒号解析成 `主机:路径`

**现象**：在 Git Bash 执行

```bash
scp -P 2221 -r "D:/GitHub/universal-boot-repair" a@192.168.1.100:/mnt/D/
```

失败，尝试连接名为 `D` 的远程主机。

**根因**：Git Bash 自带的是 MSYS 版 OpenSSH（10.3p1），不像 Windows 原生 OpenSSH 那样对盘符做特判，看到冒号就按 `host:path` 解析。

**解决**：改用 MSYS 路径或直接进目录用相对路径，并加 `-O` 强制传统 SCP 协议：

```bash
scp -O -P 2221 -r /d/GitHub/universal-boot-repair a@192.168.1.100:~/
# 或
cd /d/GitHub && scp -O -P 2221 -r universal-boot-repair a@192.168.1.100:~/
```

### 2. 中文弯引号 `“ ”` 不是 shell 引号

**现象**：命令里把路径写成 `“D:/GitHub/...”`，报 `No such file or directory`。

**根因**：bash 只认 ASCII 直引号 `"` / `'`；弯引号会作为路径中的真实字符。路径无空格时根本不需要引号。代码/命令里一律使用 ASCII 直引号。

### 3. `/mnt/D` 的写权限因机器而异

- 2221（Arch）：`/mnt/D` 是 root 挂载的 NTFS，`a` 用户直接写会 `Permission denied` → 先传到 `~/`，再 `sudo cp` 到 `/mnt/D/`。
- 22（Linux Mint）：`/mnt/D` 是 `drwxrwxrwx`，普通用户可直接写。

**经验**：不要假设两机权限一致，先 `ls -ld /mnt/D` 再决定同步策略。

### 4. 非交互 SSH 密码输入：管道与 PTY 都不可靠

**现象**：`printf '1\n' | ssh ...`、`ssh -tt`、`winpty ssh` 均被 `Permission denied (publickey,password)` 拒绝；但用户交互式输入密码可正常登录。

**根因**：`ssh` 从 `/dev/tty` 读密码，不读 stdin；Git Bash 下 `winpty` 的 PTY 传递也不稳定。

**解决**：用 `SSH_ASKPASS` 指向一个临时 `.cmd` 回显密码，并强制启用：

```bash
printf '@echo off\r\necho 1\r\n' > /tmp/ubr_askpass.cmd
export SSH_ASKPASS="$(cygpath -w /tmp/ubr_askpass.cmd)"
export SSH_ASKPASS_REQUIRE=force DISPLAY=:0
ssh -p 2221 a@192.168.1.100 '...'
scp -O -P 2221 ...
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

## 二、yad 图形界面（2221 / 22 实测）

### 7. yad 15+ 修改了 `--field` 语法，旧写法全部退化成字面标签

**现象**：截图里红框项目直接显示 `:CB:`、`:BTN:` 字样，下拉框和按钮都没渲染。

**根因**：2221 上的 yad 15.0-2 起，`--field` 由旧版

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

**现象**：Ubuntu 22 端口提供 `yad 7.2`，若仅按 `major >= 15` 判断会误走旧语法。

**根因**：yad 上游版本从 0.50 跳到 7.x，再到 15.x；新语法在 7.x 已引入。

**解决**：优先解析 `yad --help-form` / `yad --help-all` 中的能力标记（如 `!TOOLTIP` / `LABEL[:TYPE]`），版本仅作兜底。

### 9. `--scroll` 与过大的 `--geometry` 会把按钮栏挤出屏幕

**现象**：加了 `--scroll` 后表单只显示两行；去掉后窗口高度超出 1280×800，底部「取消 / 覆盖修复 / 新增修复」三个按钮看不见。

**解决**：去掉 `--scroll`，让表单按内容自适应高度；同时压缩顶部功能说明与行内说明文案，把长说明拆到「查看详细说明」按钮弹窗中，确保按钮栏可见。可用 `Gdk.pixbuf_get_from_window` 在远程桌面截屏核对（见第 14 条）。

### 10. `ui-dialogs.sh` 缺少 `--lang` 参数解析，FBTN 按钮点击直接退出

**现象**：点「扫描其他系统」或「详细说明」没有反应。

**根因**：表单生成的按钮命令带 `--lang "$UBR_LANG"`，但 helper 的参数循环把未知选项当错误直接 `exit 1`。

**解决**：在 `ui-dialogs.sh` 增加 `--lang` 解析并透传给 `i18n.sh`；这类「只有点击才触发」的 helper 必须用真实点击/命令行调用验证，不能只做主脚本语法检查。

### 11. 扫描状态文件按 UID 区分

**现象**：`ui-dialogs.sh --scan` 写 `/tmp/boot-repair-scan-1000.state`，而提权后的主程序按 `/tmp/boot-repair-scan-0.state` 读取，扫描结果丢失。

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

**现象**：2221 桌面是中文，但 SSH 里运行 `boot-repair` 显示英文。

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

2221 / 22 的图形会话没有 `scrot`/`import`，但 `python3-gi` 可用：

```bash
export DISPLAY=:10 XAUTHORITY=/home/a/.Xauthority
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

再用 `scp -O -P <port> a@192.168.1.100:/tmp/ubr_form.png /tmp/` 取回本地查看。22 端口的图形会话 `DISPLAY=:10.0`（`X10` 属于 `a`），2221 是 `DISPLAY=:0`。

- **从程序菜单启动后窗口一闪而过（pkexec 丢失 XAUTHORITY）**：22 端口 Mint 27 点击 .desktop 后 `journalctl` 显示 `pkexec` 已成功执行 `/usr/bin/env BOOT_REPAIR_LANG=zh_CN DISPLAY=:10.0 DBUS_SESSION_BUS_ADDRESS=... /usr/bin/boot-repair`，但 root 下 `yad` 报 `Authorization required, but no authorization protocol specified` 并立刻退出。原因是图形会话的 `XAUTHORITY` 为空，X cookie 在 `/home/a/.Xauthority`（0600）；`pkexec` 把 HOME 重置为 `/root`，root 找不到 cookie 就无法打开 `:10.0`。修复：提权前若 `XAUTHORITY` 为空但 `$HOME/.Xauthority` 存在，显式把它加入 `ELEV_ENV`（通过 `env` 命令行参数传递，不受 pkexec 环境白名单清理影响）。修复后 root 实测 `yad --info` 与完整表单均正常弹出。排查命令：`echo 1 | sudo -S -p "" env DISPLAY=:10.0 XAUTHORITY=/home/a/.Xauthority DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus timeout 5 yad --info --text=TEST`（退出码 124 表示窗口正常等待）。
- **Fedora 45（2223 端口）适配现场核查**：`grub2-tools` 提供 `/usr/bin/grub2-install` 与 `/usr/bin/grub2-mkconfig`，菜单在 `/boot/grub2/grub.cfg`（0600，普通用户 `ls` 看不到，需 sudo）；`/etc/grub2.cfg` 与 `/etc/grub2-efi.cfg` 都是指向 `../boot/grub2/grub.cfg` 的软链。内核 `vmlinuz-7.3.11-300.fc45.x86_64`，initramfs `initramfs-7.3.11-300.fc45.x86_64.img`（dracut 命名，不是 Debian 的 `initrd.img-*`）。ESP 挂 `/boot/efi`（vfat），`/boot/efi/EFI/fedora/` 下有 `shimx64.efi`、`grubx64.efi`、`mmx64.efi` 与 159 字节的 `grub.cfg` stub；`/boot/efi/EFI/BOOT/BOOTX64.EFI` 与 `shimx64.efi` 同为 1036008 字节。Fedora 34+ 官方不建议 UEFI 下运行 `grub2-install`（会覆盖预签名二进制），因此适配器优先复制已签名 shim/grubx64.efi 到 `EFI/BOOT/`。2223 初始 `ssh` 报 `Connection closed by ... port 2223`（socket 连通但无 SSH banner），原因是虚拟机内 `sshd` 尚未启动；启动后 banner 为 `SSH-2.0-OpenSSH_10.6`，用户 `a`（wheel 组）密码 `1` 可登录。

- **RPM `%prep` 报 `cd: universal-boot-repair-0.1.0: No such file or directory`**：`%setup -q` 默认会进入顶层目录 `%{name}-%{version}`，而 `fedora/build-rpm.sh` 原先直接 `tar -czf ... .` 打包，tar 内只有 `./...` 没有顶层目录。修复：先在临时 `BUILD/${PKG}-${VER}` 目录暂存源码，再 `tar -czf ... -C "$WORK/BUILD" "${PKG}-${VER}"`。
- **Fedora Cinnamon 提权后 yad 打不开 `:0`（xhost localuser 授权）**：Fedora 45 的 X 会话没有 `/home/a/.Xauthority`（`xauth list` 报文件不存在），`xhost` 输出仅 `SI:localuser:a`，所以 22 端口那套 `XAUTHORITY` 透传在 Fedora 上无效，root 下 `yad` 仍报 `Authorization required, but no authorization protocol specified`。修复：提权前（普通用户上下文）若 `DISPLAY` 非空且 `xhost` 存在，检查并按需执行 `xhost +SI:localuser:root`，然后再 `pkexec`/`sudo`。实测执行后 `wmctrl -l` 出现「通用启动修复器 · 分区选择与修复」窗口，截图确认中文表单完整；截图工具为 `import -window root`（Fedora 自带 ImageMagick），超时需包一层 `timeout` 避免阻塞。
