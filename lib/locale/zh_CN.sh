# Simplified Chinese message catalog for universal-boot-repair.

UBR_MSG["app_name"]="通用启动修复器"
UBR_MSG["form_title"]="通用启动修复器 · 分区选择与修复"
UBR_MSG["intro"]="软件功能：挂载另一块硬盘上的 Linux，选择 EFI、根分区 /、独立 /boot 与 /home，即可重装 GRUB、重建菜单或仅新增启动项；支持 Live ISO 与任意 Linux，并保护当前运行系统。
重要警告：部分操作会覆盖 EFI/BOOT/BOOTX64.EFI 或磁盘 MBR，选错分区可能导致无法启动，请先备份重要数据。
分区名称确认：请先用磁盘检查工具（GParted / GNOME 磁盘 / lsblk -f）核对设备名、文件系统与卷标。
EFI 信息框与启动顺序：左侧按 BootOrder 列出本机 UEFI 启动项（只读），底部「上移/下移/设为默认/超时时间/更新 GRUB」调用 efibootmgr 与原生 GRUB 命令管理本机启动顺序与菜单；「查看 EFI 已有系统」可查看 EFI 分区内的系统启动项与属性。"

UBR_MSG["help_title"]="操作与引导模式详细说明及警告"
UBR_MSG["help_lines"]="三种操作
1. 重装 GRUB 引导器并重建菜单：执行 GRUB 引导器安装命令（覆盖 EFI/BOOT/BOOTX64.EFI 或磁盘 MBR），再重新生成 grub.cfg。适用于 GRUB 本身损坏或丢失的情况。
2. 仅重建 GRUB 菜单：不执行 GRUB 引导器安装命令，不覆盖 EFI 引导文件与 MBR；按 /etc/grub.d 模板重新生成 grub.cfg，保留原有自动生成的条目并补齐其他系统。手工直接写进 grub.cfg 的自定义条目会丢失。
3. 仅新增启动项：完全不动现有 GRUB 引导器和已有菜单内容，只在选定的 grub.cfg 末尾追加一条新 menuentry（追加前自动备份原文件）。适合 GRUB 已能正常启动、只需补一条其他 Linux 启动项的场景。

引导模式
- 自动：根据当前启动方式推断（存在 /sys/firmware/efi 为 UEFI，否则为 BIOS/Legacy）。
- UEFI：写入 FAT32 EFI 系统分区（ESP，挂载在 /boot/efi 或 /boot），使用可移动兜底路径 EFI/BOOT/BOOTX64.EFI。
- BIOS/Legacy：写入磁盘 MBR。GPT 磁盘需要 1–2 MiB 的 bios_grub 分区；确认后可在首分区前空闲区自动创建（会修改分区表）。

扫描其他系统按钮
点击「扫描其他系统」会在本机运行 os-prober，列出检测到的 Windows / 其他 Linux，并在后续重建菜单时启用 os-prober。若未安装，请先执行 pacman -S os-prober。

EFI 已有系统信息框（只读）
主窗口左侧常驻显示自动识别的 EFI 分区中已有启动项（Windows Boot Manager、GRUB、shim、systemd-boot、UEFI 兜底 BOOTX64.EFI、BCD 菜单标题及固件启动项）。点击表单底部的「查看 EFI 已有系统」可再次列出或切换 EFI 分区，选中条目后点「属性详情」可查看启动设备、启动分区、GUID、启动文件与系统路径。此操作全程只读，不会修改 EFI 分区。

UEFI 启动顺序与 GRUB 管理（BOOTICE 风格）
底部「上移 / 下移 / 设为默认 / 超时时间」通过原生 efibootmgr 修改本机固件 BootOrder 与 Timeout，「更新 GRUB」调用本机 update-grub / grub-mkconfig / grub2-mkconfig 重建菜单。这些按钮只作用于当前运行的本机系统（与跨盘修复不同），执行前请确认本机引导正常；非 UEFI 或未安装 efibootmgr 时会给出明确提示。

安全说明
程序拒绝选择当前运行系统的 /、/boot、/boot/efi 分区；不会改动 mkinitcpio、用户权限、sudoers、网络或已安装包。暂不支持 LUKS 解锁、Btrfs 子卷自动发现、LVM、systemd-boot 与 Windows BCD。"

UBR_MSG["warning_disk_tool"]="确认前请用磁盘检查工具（GParted / GNOME 磁盘 / lsblk -f）核对分区具体名称。"
UBR_MSG["field_root"]="根分区 /"
UBR_MSG["field_esp"]="EFI 分区 FAT32"
UBR_MSG["field_boot"]="独立 /boot 分区 可选"
UBR_MSG["field_home"]="独立 /home 分区 可选"
UBR_MSG["field_mode"]="引导模式"
UBR_MSG["field_action"]="操作"
UBR_MSG["field_cfg"]="启动项写入位置"
UBR_MSG["field_scan"]="扫描其他系统"
UBR_MSG["field_help"]="详细说明与警告"
UBR_MSG["none_option"]="不挂载"
UBR_MSG["btn_cancel"]="取消"
UBR_MSG["btn_start"]="开始修复"
UBR_MSG["btn_scan"]="扫描其他系统"
UBR_MSG["btn_help"]="查看详细说明"

UBR_MSG["mode_auto"]="自动 - 按当前启动方式推断（推荐）"
UBR_MSG["mode_uefi"]="UEFI - 写入 ESP 的 EFI/BOOT/BOOTX64.EFI"
UBR_MSG["mode_bios"]="BIOS/Legacy - 写入 MBR，GPT 盘需 bios_grub"

UBR_MSG["action_install"]="重装 GRUB 引导器并重建菜单（覆盖 ESP 或 MBR）"
UBR_MSG["action_menu"]="仅重建 GRUB 菜单（不动引导器，补齐启动项）"
UBR_MSG["action_add"]="仅新增启动项（保持已有 GRUB 与菜单不变，只追加一条）"

UBR_MSG["cfg_host"]="当前系统的 grub.cfg（可立即引导另一块盘）"
UBR_MSG["cfg_target"]="目标系统的 grub.cfg（保留目标原菜单）"

UBR_MSG["scan_title"]="扫描其他操作系统"
UBR_MSG["scan_running"]="正在本机运行 os-prober..."
UBR_MSG["scan_found"]="检测到的其他系统："
UBR_MSG["scan_no_os"]="未检测到其他系统。请确认硬盘已连接且已安装 os-prober。"
UBR_MSG["scan_no_prober"]="本机未安装 os-prober。请先执行 pacman -S os-prober，然后再次点击扫描。"
UBR_MSG["scan_popup_title"]="os-prober 扫描结果"
UBR_MSG["scan_status_yes"]="已扫描 - 重建菜单时启用 os-prober"
UBR_MSG["scan_status_no"]="未扫描 - 可点击「扫描其他系统」"
UBR_MSG["scan_status_none"]="已扫描 - 未发现其他系统"

UBR_MSG["cli_title"]="通用启动修复器 - 终端模式"
UBR_MSG["cli_pick_root"]="选择根分区 /"
UBR_MSG["cli_pick_esp"]="选择 EFI 分区（FAT32，UEFI 必选）"
UBR_MSG["cli_pick_boot"]="选择独立 /boot 分区（可选）"
UBR_MSG["cli_pick_home"]="选择独立 /home 分区（可选）"
UBR_MSG["cli_prompt_num"]="输入编号或设备路径"
UBR_MSG["cli_required_mark"]="（必选）"
UBR_MSG["cli_action_prompt"]="操作 [1=重装引导器并重建菜单 / 2=仅重建菜单 / 3=仅新增启动项]（默认 1）"
UBR_MSG["cli_mode_prompt"]="引导模式 [auto/uefi/bios]（默认 auto）"
UBR_MSG["cli_cfg_prompt"]="启动项写入位置 [1=当前系统 grub.cfg / 2=目标系统 grub.cfg]（默认 1）"
UBR_MSG["cli_scan_prompt"]="现在用 os-prober 扫描其他系统？[y/N]"

UBR_MSG["err_no_partitions"]="未找到可挂载分区"
UBR_MSG["err_lsblk_missing"]="缺少 lsblk"
UBR_MSG["err_root_required"]="必须选择根分区"
UBR_MSG["err_dev_not_found"]="无法解析所选分区"
UBR_MSG["err_not_block"]="不是块设备"
UBR_MSG["err_already_mounted"]="%s 已挂载在 %s，请先卸载再继续"
UBR_MSG["err_selection_failed"]="分区选择失败"
UBR_MSG["err_mount_failed"]="挂载所选分区失败"
UBR_MSG["err_invalid_mode"]="无效的引导模式"
UBR_MSG["err_invalid_action"]="无效的操作"
UBR_MSG["err_invalid_ui"]="无效的 --ui"
UBR_MSG["err_invalid_cfg"]="无效的 --grub-cfg"
UBR_MSG["err_tool_missing"]="缺失（请安装 util-linux 与 parted）"
UBR_MSG["err_no_chroot"]="未找到 arch-chroot 或 chroot"
UBR_MSG["err_no_platform"]="缺少目标发行版对应的平台适配文件"
UBR_MSG["err_lib_missing"]="找不到库目录"
UBR_MSG["err_root_priv_required"]="需要 root 权限；请用 sudo 或 pkexec 重新运行"
UBR_MSG["err_unknown_opt"]="未知参数（请查看 --help）"
UBR_MSG["err_running_root"]="禁止把当前运行系统的 / 作为修复目标"
UBR_MSG["err_running_dev"]="拒绝操作：%s 是当前运行系统正在使用的分区。请只选择另一块硬盘上的目标系统分区。"
UBR_MSG["err_no_esp"]="未在 /boot/efi 或 /boot 找到 FAT32 ESP；请选择 FAT32 格式 EFI 分区"
UBR_MSG["err_no_disk"]="无法确定 BIOS 目标磁盘；请传入 --disk /dev/sdX"
UBR_MSG["err_no_kernel"]="目标系统 /boot 中未找到内核或 initramfs，无法生成启动项。请改用重装或重建菜单操作，或检查 /boot 分区。"
UBR_MSG["err_no_grub_cfg"]="找不到 GRUB 菜单文件"
UBR_MSG["err_entry_exists"]="%s 中已存在该根分区 UUID 的 boot-repair 启动项，未重复添加"
UBR_MSG["err_cancelled"]="用户已取消"
UBR_MSG["err_grub_mkconfig"]="GRUB 菜单重建失败"
UBR_MSG["err_no_prober_target"]="目标系统未安装 os-prober（pacman -S os-prober 后可检测 Windows/其他 Linux）"
UBR_MSG["err_dry_root_guard"]="禁止把当前运行系统的 / 作为修复目标"

UBR_MSG["log_target_root"]="目标根目录"
UBR_MSG["log_mode"]="引导模式"
UBR_MSG["log_esp"]="ESP"
UBR_MSG["log_bios_disk"]="BIOS 目标磁盘"
UBR_MSG["log_cfg_file"]="GRUB 菜单文件"
UBR_MSG["log_done"]="完成"
UBR_MSG["log_dry_install_uefi"]="[dry-run] chroot: grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck"
UBR_MSG["log_dry_install_bios"]="[dry-run] chroot: grub-install --target=i386-pc --recheck <DISK>"
UBR_MSG["log_dry_menu"]="[dry-run] chroot: 重建 GRUB 菜单"
UBR_MSG["log_dry_add"]="[dry-run] 追加 menuentry 到"
UBR_MSG["log_added_entry"]="已将启动项追加到 %s（备份：%s）"

UBR_MSG["confirm_uefi"]="重装 UEFI GRUB 到 %s？将覆盖 EFI/BOOT/BOOTX64.EFI。"
UBR_MSG["confirm_bios"]="重装 BIOS GRUB 到 %s？将覆盖 MBR / BIOS Boot Partition。"
UBR_MSG["confirm_same_disk"]="目标磁盘 %s 与当前运行系统同盘，覆盖 MBR 可能影响当前系统启动。确定继续？"
UBR_MSG["confirm_bios_grub"]="GPT 磁盘 %s 缺少 bios_grub 分区，是否在首分区前空闲区创建？这会修改分区表。"
UBR_MSG["confirm_add"]="为 %s 向 %s 追加新启动项？已有 GRUB 与菜单条目保持不变，并会先创建备份。"
UBR_MSG["warn_running"]="警告：目标是当前运行系统自身的 EFI/GRUB，改动将直接作用于本机。"
UBR_MSG["confirm_running"]="你选择了当前运行系统自身的 EFI/GRUB。修改失败可能导致本机无法启动，请务必先备份 ESP 与 GRUB 配置。确定继续？"

UBR_MSG["info_install_done"]="GRUB 引导器与启动菜单已修复完成，可以重启验证。"
UBR_MSG["info_menu_done"]="已重建 grub.cfg（未覆盖 EFI/MBR 引导文件），可以重启验证。"
UBR_MSG["info_add_done"]="已向 GRUB 菜单追加新启动项，原有条目保持不变，可以重启验证。"

UBR_MSG["usage_header"]="用法：%s [选项]"
UBR_MSG["usage_desc"]="默认（不带 --root）：打开分区选择界面，自动挂载所选分区，修复 GRUB，退出时自动卸载。"
UBR_MSG["usage_options"]="  --root DIR       使用已挂载的目标根（跳过分区选择 UI）
  --esp DEV        配合 --root，将 ESP 挂载到 --root/boot/efi
  --boot DEV       配合 --root，将 /boot 挂载到 --root/boot
  --home DEV       配合 --root，将 /home 挂载到 --root/home
  --mode MODE      auto | uefi | bios（覆盖界面选择）
  --action ACTION  install | menu | add（add 仅追加启动项）
  --grub-cfg FILE  add 操作追加到的 grub.cfg（默认当前系统 grub.cfg）
  --disk DEV       BIOS 模式目标磁盘（默认由根分区推导）
  --ui BACKEND     auto | gtk | cli
  --lang LANG      界面语言：en | zh_CN | zh_TW（默认随系统语言）
  --yes            跳过确认框
  --allow-running  允许直接修复当前运行系统自身的 EFI/GRUB（--root /），跳过额外警告确认
  --dry-run        只打印计划，不挂载也不写入
  -h, --help       显示帮助"
UBR_MSG["usage_footer"]="可从任意 Linux 环境运行，自动通过 pkexec 或 sudo 提权。
既可修复本机 EFI/GRUB，也可修复其它盘上的目标系统；操作本机前会额外确认。
图形界面需要 PyGObject + GTK3（Arch：python-gobject gtk3；Debian：python3-gi gir1.2-gtk-3.0；Fedora：python3-gobject gtk3）。"

UBR_MSG["inline_mode"]="引导模式 - 自动：按当前启动方式推断（推荐）；UEFI：写入 ESP 的 EFI/BOOT/BOOTX64.EFI\nBIOS/Legacy：写入磁盘 MBR，GPT 盘需 bios_grub 分区（会修改分区表）。"
UBR_MSG["inline_action"]="操作 - 重装 GRUB 引导器并重建菜单：覆盖 ESP/MBR；仅重建菜单：不动引导器，按模板重建\n仅新增启动项：不动现有 GRUB 与菜单，只追加一条 menuentry。"
UBR_MSG["inline_action2"]="底部按钮说明 - 已移除风险较高的「覆盖修复」；「新增修复（选择 EFI）」不动现有 GRUB，只追加启动项。安装/重建操作仅可通过命令行 --action 使用。"
UBR_MSG["inline_cfg"]="启动项写入位置 - 仅「新增启动项」生效：当前系统 = 本机 grub.cfg（可立即引导另一块盘）\n目标系统 = 挂载系统的 grub.cfg。"
UBR_MSG["inline_help"]="详细说明与警告 - 点击下方按钮查看三种操作区别、覆盖风险、分区名称确认方法与安全边界。"
UBR_MSG["btn_overwrite"]="覆盖修复（选择 EFI）"
UBR_MSG["btn_add"]="新增修复（选择 EFI）"
UBR_MSG["err_efi_required"]="UEFI 模式需要先选择 EFI 分区（FAT32），请从上方 EFI 分区下拉框中选择。"

UBR_MSG["log_target_distro"]="目标系统：%s（%s）"
UBR_MSG["warn_secure_boot"]="本机已启用 Secure Boot。Ubuntu/Debian 目标若写入未签名的 BOOTX64.EFI 可能被固件拒绝；如 ESP 上存在已签名 shim 将优先使用。"

# EFI 已有系统信息框（只读，类似 BOOTICE 的列表 + 属性布局）
UBR_MSG["btn_efi_entries"]="查看 EFI 已有系统"
UBR_MSG["efi_title"]="EFI 分区已有启动项"
UBR_MSG["efi_part_summary"]="设备：%s | 大小：%s | 文件系统：%s | UUID：%s | 磁盘：%s"
UBR_MSG["efi_col_title"]="启动项"
UBR_MSG["efi_col_type"]="类型"
UBR_MSG["efi_col_file"]="启动文件"
UBR_MSG["efi_col_part"]="分区 / GUID"
UBR_MSG["efi_btn_props"]="属性详情"
UBR_MSG["efi_btn_back"]="返回列表"
UBR_MSG["efi_prop_window"]="启动项属性"
UBR_MSG["efi_prop_device"]="启动设备"
UBR_MSG["efi_prop_partition"]="启动分区"
UBR_MSG["efi_prop_devfile"]="设备文件"
UBR_MSG["efi_prop_guid"]="GUID"
UBR_MSG["efi_prop_title"]="菜单标题"
UBR_MSG["efi_prop_file"]="启动文件"
UBR_MSG["efi_prop_path"]="系统路径"
UBR_MSG["efi_prop_type"]="系统类型"
UBR_MSG["efi_prop_note"]="备注"
UBR_MSG["efi_no_dev"]="尚未选择 EFI 分区（%s），请先选择 FAT32 格式的 EFI 分区。"
UBR_MSG["efi_scan_failed"]="无法读取 %s 中的启动项（只读挂载失败）。"
UBR_MSG["efi_no_entries"]="该 EFI 分区中未发现启动项。\n%s"
UBR_MSG["efi_view_prompt"]="是否查看所选 EFI 分区中已有的系统？"

# BOOTICE-style UEFI boot order / GRUB management (native commands)
UBR_MSG["btn_close"]="关闭"
UBR_MSG["btn_ok"]="确定"
UBR_MSG["efi_bm_title"]="UEFI 启动项与 GRUB 管理"
UBR_MSG["efi_bm_up"]="↑"
UBR_MSG["efi_bm_down"]="↓"
UBR_MSG["efi_bm_default"]="默认"
UBR_MSG["efi_bm_timeout"]="超时"
UBR_MSG["efi_bm_update_grub"]="更新 GRUB/EFI"
UBR_MSG["efi_tab_uefi"]="UEFI"
UBR_MSG["efi_tab_grub"]="GRUB"
UBR_MSG["efi_tab_active"]="● %s"
UBR_MSG["efi_grub_title"]="GRUB 启动菜单"
UBR_MSG["efi_grub_no_cfg"]="未找到 grub.cfg"
UBR_MSG["efi_grub_entry_tag"]="GRUB"
UBR_MSG["efi_grub_timeout_title"]="设置 GRUB 菜单超时（待固化）"
UBR_MSG["efi_grub_timeout_prompt"]="当前超时：%s 秒。请输入新的超时秒数（0 = 不等待），点击「更新 GRUB/EFI」后生效："
UBR_MSG["efi_bm_default_tag"]="默认"
UBR_MSG["efi_bm_timeout_title"]="设置 UEFI 启动菜单超时（待固化）"
UBR_MSG["efi_bm_timeout_prompt"]="当前超时：%s 秒。请输入新的超时秒数（0 = 不等待），点击「更新 GRUB/EFI」后生效："
UBR_MSG["efi_bm_ok"]="操作完成：%s\n%s"
UBR_MSG["efi_bm_fail"]="操作失败：%s\n%s"
UBR_MSG["efi_bm_no_selection"]="请先在左侧列表中选择一个启动项。"
UBR_MSG["efi_bm_not_efi"]="当前系统不是 UEFI 启动，无法管理固件启动顺序。"
UBR_MSG["efi_bm_no_tool"]="缺少 efibootmgr，请先安装（apt install efibootmgr / pacman -S efibootmgr / dnf install efibootmgr）。"
UBR_MSG["efi_bm_read_failed"]="无法通过 efibootmgr 读取 UEFI 启动项。"
UBR_MSG["efi_bm_write_failed"]="写入 UEFI 固件启动配置失败（efibootmgr）。"
UBR_MSG["efi_bm_not_in_order"]="启动项 %s 不在当前 BootOrder 中。"
UBR_MSG["efi_bm_boundary"]="已位于启动顺序的首位或末位，无法继续移动。"
UBR_MSG["efi_bm_bad_timeout"]="超时秒数无效：%s（应为 0-65535 的整数）。"
UBR_MSG["efi_bm_no_grub"]="未找到 update-grub / grub2-mkconfig / grub-mkconfig。"
UBR_MSG["efi_bm_staged_order"]="已暂存启动顺序：%s\n点击「更新 GRUB/EFI」后固化生效。"
UBR_MSG["efi_bm_staged_default"]="已暂存默认启动项：%s\n点击「更新 GRUB/EFI」后固化生效。"
UBR_MSG["efi_bm_staged_timeout"]="已暂存超时：%s 秒\n点击「更新 GRUB/EFI」后固化生效。"
UBR_MSG["efi_bm_no_pending"]="没有待固化的更改。"
UBR_MSG["efi_bm_committed_order"]="已固化启动顺序：%s"
UBR_MSG["efi_bm_committed_timeout"]="已固化超时：%s 秒"
UBR_MSG["efi_bm_hide_menu"]="隐藏 GRUB 菜单"
UBR_MSG["efi_bm_staged_hidden_on"]="已暂存：隐藏 GRUB 菜单，点击「更新 GRUB/EFI」后生效"
UBR_MSG["efi_bm_staged_hidden_off"]="已暂存：显示 GRUB 菜单，点击「更新 GRUB/EFI」后生效"
UBR_MSG["efi_bm_committed_hidden_hide"]="GRUB 菜单：隐藏（开机按住 Shift 可显示）"
UBR_MSG["efi_bm_committed_hidden_show"]="GRUB 菜单：显示"
UBR_MSG["efi_bm_local_nvram_pending"]="提示：本机 UEFI NVRAM 仍有待固化更改，请切回 UEFI 视图点击「更新 GRUB/EFI」使其生效。"
UBR_MSG["efi_bm_commit_title"]="更新 GRUB/EFI"
UBR_MSG["efi_bm_commit_ok"]="GRUB 与 EFI 更改已固化：\n%s"
UBR_MSG["efi_bm_commit_fail"]="固化失败：\n%s"
UBR_MSG["efi_bm_only_uefi"]="当前视图无法执行此操作，请先选择一个启动项。"
UBR_MSG["btn_pick_esp"]="选择 EFI 分区"
UBR_MSG["efi_pick_title"]="选择目标 EFI 分区"
UBR_MSG["efi_pick_prompt"]="请选择要管理的 EFI 分区（可查看并编辑其它硬盘上的 EFI 启动菜单）："
UBR_MSG["efi_pick_none"]="未发现可选的 FAT/FAT32 EFI 分区。"
UBR_MSG["efi_pick_current"]="当前目标：%s"
UBR_MSG["efi_pick_reset"]="恢复本机"
UBR_MSG["efi_esp_not_found"]="EFI 分区不可用：%s"
UBR_MSG["efi_esp_readonly"]="EFI 分区 %s 已只读挂载在 %s，无法写入。"
UBR_MSG["efi_esp_mount_failed"]="无法以读写方式挂载 EFI 分区 %s。"
UBR_MSG["efi_grub_detail_title"]="GRUB 启动项详情与编辑"
UBR_MSG["efi_grub_detail_config"]="配置文件：%s（行 %s-%s）"
UBR_MSG["efi_grub_detail_name"]="菜单标题"
UBR_MSG["efi_grub_detail_linux"]="linux 行（内核与参数）"
UBR_MSG["efi_grub_detail_initrd"]="initrd 行"
UBR_MSG["efi_grub_detail_extra"]="其它菜单语句（GRUB 语法，可留空）"
UBR_MSG["efi_grub_detail_saved"]="已保存启动项：%s"
UBR_MSG["efi_grub_detail_failed"]="保存启动项失败：%s"
UBR_MSG["efi_grub_detail_no_cfg"]="未找到可编辑的 GRUB 配置文件。"
UBR_MSG["efi_detail_title"]="UEFI 启动项详情"
UBR_MSG["efi_detail_body"]="启动编号：%s
名称：%s
状态：%s
设备路径：%s

UEFI 固件启动项保存在本机 NVRAM 中，可用底部工具栏调整顺序与超时。"
UBR_MSG["efi_bm_edit"]="编辑启动项"
UBR_MSG["efi_bm_delete"]="删除"
UBR_MSG["efi_bm_delete_title"]="删除启动项"
UBR_MSG["efi_bm_delete_prompt"]="确定删除「%s」吗？\n需要点击更新GRUB/EFI才生效，点击取消即可恢复。"
UBR_MSG["efi_bm_staged_delete"]="已标记待删除：%s\n需要点击更新GRUB/EFI才生效，点击取消即可恢复。"
UBR_MSG["efi_bm_deleted_tag"]="待删除"
UBR_MSG["efi_bm_restored"]="已恢复：%s"
UBR_MSG["efi_bm_deleted"]="已删除：%s"
UBR_MSG["efi_bm_delete_failed"]="删除启动项失败：%s"
UBR_MSG["efi_bm_no_delete"]="至少保留一个启动项，不能全部删除。"
UBR_MSG["btn_backup"]="备份 GRUB/EFI"
UBR_MSG["btn_restore"]="恢复 GRUB/EFI"
UBR_MSG["backup_title"]="备份 GRUB/EFI"
UBR_MSG["backup_restore_title"]="恢复 GRUB/EFI"
UBR_MSG["backup_default_name"]="boot-repair-backup.tar.gz"
UBR_MSG["backup_no_path"]="未指定备份文件路径。"
UBR_MSG["backup_write_failed"]="写入备份文件失败：%s"
UBR_MSG["backup_no_file"]="备份文件不存在：%s"
UBR_MSG["backup_bad_file"]="不是有效的启动修复器备份文件（缺少 manifest）。"
UBR_MSG["backup_ok"]="备份已完成：%s\n包含 EFI 分区引导文件、UEFI 固件启动项与 GRUB 配置。"
UBR_MSG["backup_inspect_created"]="备份时间：%s"
UBR_MSG["backup_inspect_target"]="目标：%s；EFI 分区：%s（PARTUUID %s）"
UBR_MSG["backup_inspect_counts"]="UEFI 固件启动项：%s 项；GRUB 配置文件：%s 个"
UBR_MSG["backup_inspect_order"]="BootOrder：%s；Timeout：%s"
UBR_MSG["backup_restore_prompt"]="将从备份恢复 EFI 引导文件、UEFI 固件启动项与 GRUB 配置：\n\n%s\n\n当前文件会先另存为 .ubr-bak。是否继续？"
UBR_MSG["backup_restore_ok"]="恢复已完成：\n%s\n请重启验证启动项。"
UBR_MSG["backup_restored_file"]="已恢复：%s"
UBR_MSG["backup_restore_failed"]="恢复失败：%s"
UBR_MSG["backup_no_efi"]="当前系统非 UEFI，跳过固件启动项恢复。"
UBR_MSG["backup_nvram_created"]="已重建固件启动项：%s"
UBR_MSG["backup_nvram_failed"]="重建固件启动项失败：%s"
UBR_MSG["backup_nvram_skipped"]="跳过无法自动重建的固件启动项：%s"
UBR_MSG["backup_nvram_order"]="已恢复 BootOrder：%s"
UBR_MSG["backup_nvram_timeout"]="已恢复 Timeout：%s 秒"
UBR_MSG["backup_restored_efi_count"]="已恢复 EFI 引导文件：%s 个"

UBR_MSG["efi_bm_disable_esp_title"]="删除 UEFI 启动项"
UBR_MSG["efi_bm_disable_esp_prompt"]="部分主板开机时会重新扫描 EFI 分区，使刚删除的启动项再次出现。\n建议同时把对应的 EFI 引导文件备份并移出 EFI 分区，再删除 NVRAM 启动项。"
UBR_MSG["efi_bm_disable_esp_check"]="同时备份并禁用 EFI 分区中的引导文件（防止重启后重建）"
UBR_MSG["efi_bm_disable_esp_dir"]="备份目录"
UBR_MSG["efi_bm_disable_esp_browse"]="浏览..."
UBR_MSG["efi_bm_disable_esp_need_dir"]="请选择一个位于 EFI 分区之外、已存在且可写的备份目录。"
UBR_MSG["efi_bm_disable_esp_failed"]="禁用 EFI 分区引导文件失败：\n%s"
UBR_MSG["efi_disable_bad_args"]="用法：efi-disable.sh --backup-dir 目录 --bootnum BootXXXX ..."
UBR_MSG["efi_disable_bad_dir"]="备份目录不存在或不可写：%s"
UBR_MSG["efi_disable_no_blkid"]="需要 blkid 才能定位 EFI 分区"
UBR_MSG["efi_disable_no_sha256"]="需要 sha256sum 才能校验备份"
UBR_MSG["efi_disable_in_esp"]="备份目录不能位于 EFI 分区内"
UBR_MSG["efi_disable_no_match"]="无法从所选启动项解析出 EFI 引导文件路径"
UBR_MSG["efi_disable_esp_mount"]="无法定位或挂载 EFI 分区（UUID %s）"
UBR_MSG["efi_disable_nothing"]="未找到需要禁用的 EFI 分区引导文件"
UBR_MSG["efi_disable_no_space"]="备份目录可用空间不足：%s"
UBR_MSG["efi_disable_copy_failed"]="备份失败：%s"
UBR_MSG["efi_disable_verify_failed"]="备份校验失败：%s"
UBR_MSG["efi_disable_done"]="已禁用 %s 个 EFI 分区引导文件，备份保存至 %s"
