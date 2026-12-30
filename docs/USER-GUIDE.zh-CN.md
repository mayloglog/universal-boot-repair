# 用户指南

> [English](USER-GUIDE.md) | 简体中文 | [主说明](../docs/README.zh-CN.md) | [本机与测试机踩坑记录](PITFALLS.zh-CN.md)

本指南带你从「硬盘上装了 Linux / Windows」一步步做到：熟练设置 EFI 启动顺序与默认项、手动添加与修改 GRUB 启动项、从零开始在 Linux 下加入 Windows 启动项。下文按钮名称与 [英文 README](../README.md) 中的英文界面截图一一对应。

> **状态提醒**：界面与操作流程已完善，但本工程仍需要大量真实硬件测试。任何写入 EFI 分区、NVRAM 或 `grub.cfg` 的操作之前，请先备份。

---

## 0. 开始之前

### 分清「本机」与「目标」

| 概念 | 含义 |
|---|---|
| **本机 / 当前运行系统** | 你现在启动进的 Linux（Live ISO 或已装系统）。`efibootmgr` 与 `UEFI` 视图始终管理**当前这台机器**的固件 NVRAM。 |
| **目标系统** | 另一块硬盘上的系统。`GRUB` 视图与「选择 EFI 分区」可指向目标盘的 ESP，而不改动本机的 `/etc/default/grub` 与 `/boot/grub/grub.cfg`。 |

### 先执行这三条命令

```bash
lsblk -f                       # 找出 FAT32 的 EFI 分区、根分区、/boot、Windows 分区
sudo efibootmgr -v             # 当前 UEFI 固件启动项、BootOrder、Timeout
sudo findmnt -T /boot/efi      # 当前系统 ESP 挂载点
```

**ESP（EFI 系统分区）** 是带 `boot, esp` 标志的 FAT32 分区，通常 100–512 MiB。常见内容：

- Linux：`EFI/ubuntu/shimx64.efi`、`EFI/grub/grubx64.efi`、`EFI/BOOT/BOOTX64.EFI`
- Windows：`EFI/Microsoft/Boot/bootmgfw.efi` 与 `EFI/Microsoft/Boot/BCD`

### 安全准则

1. **先点「备份 GRUB/EFI」**，把 `.tar.gz` 存到 ESP 之外（如 `/home` 或 U 盘）。备份包含 ESP 的 `EFI/` 文件、`efibootmgr -v`、BootOrder/Timeout 与 GRUB 配置文件。
2. 右侧修复表单可选当前运行系统的 `/`、`/boot`、`/boot/efi` 来修复本机，但会弹出明确警告并要求再次确认；不熟悉时请只选另一块盘的目标分区。CLI 修复本机可用 `boot-repair --root / --allow-running --action menu|install|add`。
3. `UEFI` 视图的排序/默认/超时/删除只作用于**当前运行的本机**；`GRUB` 视图作用于「选择 EFI 分区」所选的 ESP。
4. 所有改动都先暂存，点「更新 GRUB/EFI」才真正写入；点「取消」、关闭窗口或按 Esc 可全部撤销。

### 启动方式

```bash
boot-repair                      # 普通用户直接运行，自动通过 pkexec / sudo 提权
BOOT_REPAIR_LANG=zh_CN boot-repair  # 强制简体中文（或 boot-repair --lang zh_CN）
```

装有 PyGObject/GTK3 时使用自绘 GTK3 主面板（README 中的截图），所有辅助弹窗也统一使用 GTK3；无图形环境或缺少 PyGObject/GTK3 时自动降级到终端界面，底层命令相同。

---

## 1. 英文界面速览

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
│ ↑ ↓ Default Delete Timeout Update GRUB/EFI │ Backup GRUB/EFI  Restore GRUB/EFI │ Cancel  Add repair (select EFI) │
└───────────────────────────────┴──────────────────────────────────────────────┘
```

| 区域 | 作用 |
|---|---|
| 左栏顶部 `UEFI` / `GRUB` | 切换左侧列表：本机固件 `Boot####`（按 BootOrder 排序）或所选 ESP 解析出的 `grub.cfg` 顶层 `menuentry` / `submenu`。 |
| `Select EFI Partition` | 选择任意 FAT/FAT32 EFI 分区（**包括其它硬盘**），右侧「EFI 分区」下拉框同步更新。Ubuntu/Debian/Fedora 的 ESP 若只有 `search.fs_uuid` + `configfile` 存根，会自动跟随到目标根分区的真实 `grub.cfg`。 |
| 启动项列表 | 单击选中；`GRUB` 视图下**双击**打开编辑窗口。 |
| `↑` / `↓` / `Default` / `Delete` / `Timeout` | 在当前视图中**暂存**更改（见第 2 节）。 |
| `Update GRUB/EFI` | **固化**所有暂存更改，调用原生命令，这是唯一真正写入的步骤。 |
| `Backup GRUB/EFI` / `Restore GRUB/EFI` | 弹出文件保存/读取框，生成与恢复便携 `.tar.gz` 快照（见第 5 节）。 |
| `Cancel` / `Add repair (select EFI)` | 不写入直接退出 / 向所选 `grub.cfg` 追加一条 Linux 启动项。风险较高的「覆盖修复」按钮已移除，重装/重建菜单仅保留命令行 `--action install|menu`。 |

---

## 2. 任务一：设置 EFI（顺序、默认项、超时、删除）

这是工具中类似 BOOTICE 的部分，**所有操作先暂存**，确认无误后再固化。

### 2.1 选择目标 ESP

1. 点击 **`Select EFI Partition`**。
2. 选中目标 ESP（例如 `/dev/nvme0n1p1 · 428M · vfat · /dev/nvme0n1`），或选 `Reset to local ESP` 回到本机 ESP。
3. 确认右侧 `EFI partition FAT32` 下拉框已同步为同一设备。

### 2.2 设置默认系统与启动顺序

**`UEFI` 视图**（修改当前机器固件 NVRAM）：

1. 点击 `UEFI`，列表第一项即当前 `BootOrder` 默认项，带 `· default` 标记。
2. 选中目标项点 **`Default`**（移到 BootOrder 首位），或用 **`↑` / `↓`** 微调位置。
3. 可选：点 **`Timeout`** 输入固件菜单等待秒数。
4. 点 **`Update GRUB/EFI`** 固化。等价原生命令：
   ```bash
   sudo efibootmgr -o 0000,0004,0005     # 启动顺序
   sudo efibootmgr -t 5                  # 超时秒数
   ```

**`GRUB` 视图**（修改所选 ESP 的 GRUB 菜单）：

1. 点击 `GRUB`，列表为解析出的 `grub.cfg` 顶层项，`· default` 为默认项。
2. 选中后点 **`Default`**，或用 **`↑` / `↓`** 调整顺序。
3. 可选：点 **`Timeout`** 设置 `GRUB_TIMEOUT`。
4. 点 **`Update GRUB/EFI`**。工具调用本机 `update-grub` / `grub-mkconfig` / `grub2-mkconfig` 重建菜单，重排顶层 `menuentry` / `submenu` 块，并写 `GRUB_DEFAULT` / `GRUB_TIMEOUT`（编辑其它盘 ESP 时直接写目标 `grub.cfg` 的 `set default="N"` / `set timeout=N`）。以标题作为稳定标识，重排后默认项不会错位。

### 2.3 安全删除启动项

1. 选中一项点击 **`Delete`**。
2. 确认框提示：「确定删除「<项>」吗？需要点击更新GRUB/EFI才生效，点击取消即可恢复。」
3. 点「确定」仅**标记待删除**：该项移到列表末尾，显示删除线 +「待删除」。
4. 撤销方式：再次点击该待删除项并点 **`Delete`**（开关式恢复），或点对话框/主窗口「取消」、按 Esc 丢弃**全部**暂存。
5. 点 **`Update GRUB/EFI`** 才真正删除：
   - UEFI：`sudo efibootmgr -b 0003 -B`，再 `efibootmgr -o <剩余顺序>`（拒绝删空所有启动项）。
   - GRUB：从 `grub.cfg` 移除对应 `menuentry` / `submenu` 块、重算 `set default="N"` / `GRUB_DEFAULT`，并记录已删标题防止下次 `update-grub` 被 os-prober 复活。

### 2.4 只读查看 EFI 启动项

在 `UEFI` 列表中选中一项即可看到固件设备路径、GUID 与引导文件；「查看 EFI 已有系统」可浏览任意 ESP 中的 Windows Boot Manager（含 BCD 标题）、GRUB、shim、systemd-boot `loader/entries`、`EFI/BOOT/BOOTX64.EFI`，全程只读。

---

## 3. 任务二：手动新增 / 修改 GRUB 启动项

按需求选三种方式之一。

### 3.1 在 GUI 中修改已有 GRUB 项（最快）

1. 点 **`Select EFI Partition`** 选择目标盘的 ESP。
2. 切到 **`GRUB`** 视图；若 ESP 只有存根，会自动解析目标真实 `grub.cfg`。
3. **双击**某项，弹出详情编辑框，四个字段：
   - **Name（名称）**：`menuentry '...'` 中的标题
   - **Linux line（linux 行）**：内核路径 + `root=UUID=...` + 内核参数
   - **Initrd line（initrd 行）**：initramfs 路径
   - **Other statements（其它语句）**：块内其余语句（`search`、`insmod`、`chainloader`、`set root`、`echo` 等），每行一条
4. 点 **OK** 写回目标 `grub.cfg`，并把原文件另存为 `grub.cfg.ubr-bak`。

独立 `/boot` 分区的 Linux 项示例：

```
Name:        My Arch (UUID 3f2a...)
Linux line:  /boot/vmlinuz-linux rw root=UUID=3f2a... initrd=\intel-ucode.img
Initrd line: /boot/initramfs-linux.img
Other statements:
    insmod part_gpt
    insmod ext2
    search --no-floppy --fs-uuid --set=root 1b7c-9e21
```

链载 Windows 时把 **Linux line** 与 **Initrd line** 清空，把 `search` + `chainloader` 写进 **Other statements**（见第 4 节）。

### 3.2 追加一条 Linux 启动项（不动现有菜单）

- **GUI**：右侧选好根分区 / EFI / `/boot`，`Action` 选「仅新增启动项」，`Where to add the entry` 选「当前系统」（立即能引导另一块盘）或「目标系统」（保留目标原菜单），再点 **`Add repair (select EFI)`**。
- **命令行**：
  ```bash
  sudo boot-repair --root /mnt --action add --grub-cfg host
  ```

工具从目标 `/boot` 读取 `vmlinuz-*` 与匹配的 initramfs，按根分区与 `/boot` 的 UUID 生成 `search` / `linux` / `initrd`，追加前备份 `grub.cfg.boot-repair.bak.<timestamp>`，同一根 UUID 重复执行会自动跳过。

### 3.3 建立长期有效的自定义 GRUB 项（不会被 `update-grub` 覆盖）

直接改 `grub.cfg` 会在下次 `update-grub` / `grub-mkconfig` 时被覆盖。要长期保留请在拥有 GRUB 的系统上放进 `/etc/grub.d/40_custom`：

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

之后可用本工具 `GRUB` 视图的 **`Default`** + **`Update GRUB/EFI`** 将其设为默认。

---

## 4. 任务三：从零开始在 Linux 下加入 Windows 启动项

先确认 Windows 仍在、找到它的 ESP：

```bash
lsblk -f                                  # 找 Windows 所在盘的 FAT32 ESP
sudo mount /dev/nvme0n1p1 /mnt/win-esp     # 示例：Windows ESP
ls /mnt/win-esp/EFI/Microsoft/Boot/        # 应有 bootmgfw.efi 与 BCD
sudo umount /mnt/win-esp
ESP_UUID=$(blkid -s UUID -o value /dev/nvme0n1p1); echo "$ESP_UUID"
ESP_PARTUUID=$(blkid -s PARTUUID -o value /dev/nvme0n1p1); echo "$ESP_PARTUUID"
```

> 本工具**不修复 Windows BCD**。若 `EFI/Microsoft/Boot/bootmgfw.efi` 或 BCD 丢失/损坏，请先用 Windows 安装盘「启动修复」或 `bcdboot C:\Windows /s S: /f UEFI` 修复 Windows。

下面三种方法任选其一：**方法一**最干净（不依赖 GRUB）；**方法二**把 Windows 放进 Linux 的 GRUB 菜单；**方法三**是自动探测。

### 方法一：原生 UEFI 固件启动项（推荐，独立于 GRUB）

用 `efibootmgr` 直接创建 `Boot####` 项，再用本工具 `UEFI` 视图管理默认与顺序：

```bash
sudo efibootmgr -c \
  -d /dev/nvme0n1 -p 1 \
  -L "Windows Boot Manager" \
  -l '\EFI\Microsoft\Boot\bootmgfw.efi'
sudo efibootmgr -v | grep -i "Windows"
```

- `-d` 是**整块盘**，`-p` 是 **ESP 分区号**，`-l` 是**反斜杠、以 `\` 开头**的 UEFI 路径。
- 打开 `boot-repair`，点 **`UEFI`** 视图，选中 *Windows Boot Manager*，点 **`Default`**（或 `↑` / `↓`），可选 **`Timeout`**，最后点 **`Update GRUB/EFI`**。
- 只想临时进 Windows 时，直接用固件启动菜单（一般 `F11` / `F12` / `Esc`）即可。

### 方法二：GRUB chainload 启动项（Windows 出现在 Linux 菜单中）

**方法二 A：长期有效（推荐）**——写入拥有 GRUB 的 Linux 系统的 `/etc/grub.d/40_custom`：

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
sudo update-grub              # 或 grub-mkconfig -o /boot/grub/grub.cfg
```

把 `<ESP-UUID>` 替换为前面查到的 UUID（`search.fs_uuid <ESP-UUID> root` 与 `search --no-floppy --fs-uuid --set=root` 均可，后者是标准 GRUB 写法）。

**方法二 B：用本工具 GUI 改造已有项**——若目标 `grub.cfg` 中已有可复用的 `menuentry`：

1. 点 **`Select EFI Partition`** → 选 Linux 盘的 ESP，切到 **`GRUB`**。
2. **双击**要改造成 Windows 启动器的项。
3. **Name** 改为 `Windows Boot Manager`，**Linux line** 与 **Initrd line** 清空，**Other statements** 填：
   ```
   insmod part_gpt
   insmod fat
   search --no-floppy --fs-uuid --set=root <ESP-UUID>
   chainloader /EFI/Microsoft/Boot/bootmgfw.efi
   ```
4. 点 **OK**（自动生成 `.ubr-bak` 备份），需要时再用 **`Default`** 与 **`Update GRUB/EFI`** 设为默认。

> 不要把系统中唯一一条 Linux 项直接改成 Windows 链载，否则会失去从该菜单进 Linux 的入口；优先方法二 A 或先复制一份块。

### 方法三：用 `os-prober` 自动探测

1. 点右侧 **`Scan other systems`**；若提示未安装 `os-prober`，按提示安装（`pacman -S os-prober` / `apt install os-prober` / `dnf install os-prober`）。
2. 确认扫描结果里出现 Windows。
3. 重建目标菜单：`boot-repair --root /mnt --action menu`（或在目标系统内执行 `update-grub` / `grub-mkconfig`）。`GRUB_DISABLE_OS_PROBER=false` 仅本次生效，结束后自动恢复。
4. 回到 `GRUB` 视图，选中 *Windows Boot Manager*，点 **`Default`** + **`Update GRUB/EFI`**。

### 重启前的 Windows 相关检查

- **BitLocker**：若 Windows 启用了 BitLocker，请备好恢复密钥；改动固件 NVRAM 或 Secure Boot 状态可能触发恢复流程。
- **Secure Boot**：只要 Windows 引导文件完好且已签名，`chainloader /EFI/Microsoft/Boot/bootmgfw.efi` 可在 Secure Boot 下工作；切勿替换为未签名二进制。
- **快速启动 / 休眠**：链载后 Windows 若启动失败或报磁盘错误，请在 Windows 管理员命令行执行 `powercfg /h off` 关闭快速启动与休眠。
- **双盘场景**：Linux 与 Windows 分属两块硬盘时，让各自的 `Boot####` 指向各自 ESP（`efibootmgr` 的 `-d` / `-p`，GRUB 的 `search --fs-uuid`），这样更换其中一块盘不会影响另一块。
- 重启前核对：
  ```bash
  sudo efibootmgr -v | grep -i "Windows"
  grep -i "windows" /boot/grub/grub.cfg     # 使用方法二/三时
  ```

---

## 5. 备份、恢复与回退

| 操作 | 步骤 |
|---|---|
| **备份** | 点 **`Backup GRUB/EFI`** → 选 ESP 之外的路径（如 `/home/you/boot-backup.tar.gz`）→ 保存。压缩包含 `manifest`、`efi-nvram.txt`、`efi-info.txt`、`efi-files/EFI/`、`grub-files/`。 |
| **恢复** | 点 **`Restore GRUB/EFI`** → 选备份文件 → 查看摘要（备份时间、目标 ESP、固件项数、GRUB 文件数、BootOrder/Timeout）→ 确认。当前文件先另存 `.ubr-bak`；缺失的 `Boot####` 用 `efibootmgr -c` 重建，`BootOrder` / `Timeout` 用 `efibootmgr -o` / `-t` 恢复。恢复过程**不调用 `update-grub`**，还原的 `grub.cfg` 不会被覆盖。 |
| **撤销暂存** | 点「取消」/ 关闭窗口 / 按 Esc，或再次点击「待删除」项；点「更新 GRUB/EFI」前磁盘与 NVRAM 均未改变。 |
| **手动回退** | 拷回 `.ubr-bak` / `grub.cfg.boot-repair.bak.<timestamp>`，或用 Live ISO：`sudo mount /dev/<linux-root> /mnt && sudo mount /dev/<esp> /mnt/boot/efi && sudo arch-chroot /mnt`，再按目标发行版重跑 `grub-install` 与 `grub-mkconfig` / `update-grub` / `grub2-mkconfig`。 |

---

## 6. 常用命令速查

```bash
# 查看
lsblk -f
sudo efibootmgr -v
BOOT_REPAIR_LANG=zh_CN boot-repair

# 固件默认项与超时（等同 UEFI 视图 + 更新 GRUB/EFI）
sudo efibootmgr -o 0000,0004
sudo efibootmgr -t 5

# 新增原生 Windows UEFI 启动项
sudo efibootmgr -c -d /dev/nvme0n1 -p 1 -L "Windows Boot Manager" \
  -l '\EFI\Microsoft\Boot\bootmgfw.efi'

# 右侧表单的命令行等价用法
boot-repair --dry-run
boot-repair --root /mnt --action add --grub-cfg host
boot-repair --root /mnt --action menu
boot-repair --root /mnt --mode bios --disk /dev/sda
```

## 7. 已知限制

- 不支持 LUKS 解锁、Btrfs 子卷自动发现、LVM、软 RAID、systemd-boot 与 **Windows BCD 修复**。
- 编辑其它硬盘的 `grub.cfg` 不会改变那台机器的固件 NVRAM（NVRAM 属于当前正在运行的机器）。
- 本机后续执行 `update-grub` / `grub-mkconfig` 会覆盖直接追加到 `grub.cfg` 的项；长期自定义项请写入 `/etc/grub.d/40_custom`。
- **目前仅完善了 UI 与暂存/固化流程，本工程仍需在真实 UEFI 与 BIOS + GPT 机器上做大量测试。**
