# Simplified Chinese message catalog for universal-boot-repair.

UBR_MSG["app_name"]="通用启动修复器"
UBR_MSG["form_title"]="通用启动修复器 · 分区选择与修复"
UBR_MSG["intro"]="软件功能：挂载另一块硬盘上的 Linux，选择 EFI、根分区 /、独立 /boot 与 /home，即可重装 GRUB、重建菜单或仅新增启动项；支持 Live ISO 与任意 Linux，并保护当前运行系统。
重要警告：部分操作会覆盖 EFI/BOOT/BOOTX64.EFI 或磁盘 MBR，选错分区可能导致无法启动，请先备份重要数据。
分区名称确认：请先用磁盘检查工具（GParted / GNOME 磁盘 / lsblk -f）核对设备名、文件系统与卷标。"

UBR_MSG["help_title"]="操作与引导模式详细说明及警告"
UBR_MSG["help_lines"]="三种操作
1. 重装 GRUB 引导器并重建菜单：执行 grub-install（覆盖 EFI/BOOT/BOOTX64.EFI 或磁盘 MBR），再重新生成 /boot/grub/grub.cfg。适用于 GRUB 本身损坏或丢失的情况。
2. 仅重建 GRUB 菜单：不执行 grub-install，不覆盖 EFI 引导文件与 MBR；按 /etc/grub.d 模板重新生成 /boot/grub/grub.cfg，保留原有自动生成的条目并补齐其他系统。手工直接写进 grub.cfg 的自定义条目会丢失。
3. 仅新增启动项：完全不动现有 GRUB 引导器和已有菜单内容，只在选定的 grub.cfg 末尾追加一条新 menuentry（追加前自动备份原文件）。适合 GRUB 已能正常启动、只需补一条其他 Linux 启动项的场景。

引导模式
- 自动：根据当前启动方式推断（存在 /sys/firmware/efi 为 UEFI，否则为 BIOS/Legacy）。
- UEFI：写入 FAT32 EFI 系统分区（ESP，挂载在 /boot/efi 或 /boot），使用可移动兜底路径 EFI/BOOT/BOOTX64.EFI。
- BIOS/Legacy：写入磁盘 MBR。GPT 磁盘需要 1–2 MiB 的 bios_grub 分区；确认后可在首分区前空闲区自动创建（会修改分区表）。

扫描其他系统按钮
点击「扫描其他系统」会在本机运行 os-prober，列出检测到的 Windows / 其他 Linux，并在后续重建菜单时启用 os-prober。若未安装，请先执行 pacman -S os-prober。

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

UBR_MSG["cfg_host"]="当前系统的 /boot/grub/grub.cfg（可立即引导另一块盘）"
UBR_MSG["cfg_target"]="目标系统的 /boot/grub/grub.cfg（保留目标原菜单）"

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
UBR_MSG["cli_cfg_prompt"]="启动项写入位置 [1=当前系统 /boot/grub/grub.cfg / 2=目标系统 /boot/grub/grub.cfg]（默认 1）"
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
UBR_MSG["err_grub_mkconfig"]="grub-mkconfig 失败"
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
UBR_MSG["log_dry_menu"]="[dry-run] chroot: grub-mkconfig -o /boot/grub/grub.cfg"
UBR_MSG["log_dry_add"]="[dry-run] 追加 menuentry 到"
UBR_MSG["log_added_entry"]="已将启动项追加到 %s（备份：%s）"

UBR_MSG["confirm_uefi"]="重装 UEFI GRUB 到 %s？将覆盖 EFI/BOOT/BOOTX64.EFI。"
UBR_MSG["confirm_bios"]="重装 BIOS GRUB 到 %s？将覆盖 MBR / BIOS Boot Partition。"
UBR_MSG["confirm_same_disk"]="目标磁盘 %s 与当前运行系统同盘，覆盖 MBR 可能影响当前系统启动。确定继续？"
UBR_MSG["confirm_bios_grub"]="GPT 磁盘 %s 缺少 bios_grub 分区，是否在首分区前空闲区创建？这会修改分区表。"
UBR_MSG["confirm_add"]="为 %s 向 %s 追加新启动项？已有 GRUB 与菜单条目保持不变，并会先创建备份。"

UBR_MSG["info_install_done"]="GRUB 引导器与启动菜单已修复完成，可以重启验证。"
UBR_MSG["info_menu_done"]="已重建 /boot/grub/grub.cfg（未覆盖 EFI/MBR 引导文件），可以重启验证。"
UBR_MSG["info_add_done"]="已向 GRUB 菜单追加新启动项，原有条目保持不变，可以重启验证。"

UBR_MSG["usage_header"]="用法：%s [选项]"
UBR_MSG["usage_desc"]="默认（不带 --root）：打开分区选择界面，自动挂载所选分区，修复 GRUB，退出时自动卸载。"
UBR_MSG["usage_options"]="  --root DIR       使用已挂载的目标根（跳过分区选择 UI）
  --esp DEV        配合 --root，将 ESP 挂载到 --root/boot/efi
  --boot DEV       配合 --root，将 /boot 挂载到 --root/boot
  --home DEV       配合 --root，将 /home 挂载到 --root/home
  --mode MODE      auto | uefi | bios（覆盖界面选择）
  --action ACTION  install | menu | add（add 仅追加启动项）
  --grub-cfg FILE  add 操作追加到的 grub.cfg（默认当前系统 /boot/grub/grub.cfg）
  --disk DEV       BIOS 模式目标磁盘（默认由根分区推导）
  --ui BACKEND     auto | yad | zenity | cli
  --lang LANG      界面语言：en | zh_CN | zh_TW（默认随系统语言）
  --yes            跳过确认框
  --dry-run        只打印计划，不挂载也不写入
  -h, --help       显示帮助"
UBR_MSG["usage_footer"]="可从任意 Linux 环境运行，自动通过 pkexec 或 sudo 提权。
禁止修改当前运行系统自身的 /、/boot、/boot/efi 分区。
图形界面需要：pacman -S yad（或 zenity）。"

UBR_MSG["inline_mode"]="引导模式 - 自动：按当前启动方式推断（推荐）；UEFI：写入 ESP 的 EFI/BOOT/BOOTX64.EFI\nBIOS/Legacy：写入磁盘 MBR，GPT 盘需 bios_grub 分区（会修改分区表）。"
UBR_MSG["inline_action"]="操作 - 重装 GRUB 引导器并重建菜单：覆盖 ESP/MBR；仅重建菜单：不动引导器，按模板重建\n仅新增启动项：不动现有 GRUB 与菜单，只追加一条 menuentry。"
UBR_MSG["inline_action2"]="底部按钮说明 - 「覆盖修复（选择 EFI）」执行上方所选的安装/重建操作；「新增修复（选择 EFI）」不动现有 GRUB，只追加启动项。"
UBR_MSG["inline_cfg"]="启动项写入位置 - 仅「新增启动项」生效：当前系统 = 本机 /boot/grub/grub.cfg（可立即引导另一块盘）\n目标系统 = 挂载系统的 /boot/grub/grub.cfg。"
UBR_MSG["inline_help"]="详细说明与警告 - 点击下方按钮查看三种操作区别、覆盖风险、分区名称确认方法与安全边界。"
UBR_MSG["btn_overwrite"]="覆盖修复（选择 EFI）"
UBR_MSG["btn_add"]="新增修复（选择 EFI）"
UBR_MSG["err_efi_required"]="UEFI 模式需要先选择 EFI 分区（FAT32），请从上方 EFI 分区下拉框中选择。"

UBR_MSG["log_target_distro"]="目标系统：%s（%s）"
UBR_MSG["warn_secure_boot"]="本机已启用 Secure Boot。Ubuntu/Debian 目标若写入未签名的 BOOTX64.EFI 可能被固件拒绝；如 ESP 上存在已签名 shim 将优先使用。"
