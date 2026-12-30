# Traditional Chinese message catalog for universal-boot-repair.

UBR_MSG["app_name"]="通用啟動修復器"
UBR_MSG["form_title"]="通用啟動修復器 · 分割區選擇與修復"
UBR_MSG["intro"]="軟體功能：掛載另一顆硬碟上的 Linux，選擇 EFI、根目錄 /、獨立 /boot 與 /home，即可重裝 GRUB、重建選單或僅新增啟動項目；支援 Live ISO 與任意 Linux，並保護目前運作系統。
重要警告：部分操作會覆寫 EFI/BOOT/BOOTX64.EFI 或磁碟 MBR，選錯分割區可能導致無法啟動，請先備份重要資料。
分割區名稱確認：請先用磁碟檢查工具（GParted / GNOME 磁碟 / lsblk -f）核對裝置名稱、檔案系統與標籤。"

UBR_MSG["help_title"]="操作與開機模式詳細說明及警告"
UBR_MSG["help_lines"]="三種操作
1. 重裝 GRUB 開機載入器並重建選單：執行 grub-install（覆寫 EFI/BOOT/BOOTX64.EFI 或磁碟 MBR），再重新產生 /boot/grub/grub.cfg。適用於 GRUB 本身損毀或遺失的情況。
2. 僅重建 GRUB 選單：不執行 grub-install，不覆寫 EFI 開機檔與 MBR；依 /etc/grub.d 範本重新產生 /boot/grub/grub.cfg，保留原有自動產生的項目並補齊其他系統。手動直接寫入 grub.cfg 的自訂項目會遺失。
3. 僅新增啟動項目：完全不動現有 GRUB 開機載入器與已有選單內容，只在指定的 grub.cfg 末尾追加一筆新 menuentry（追加前自動備份原檔）。適合 GRUB 已能正常啟動、只需補一筆其他 Linux 啟動項目的情境。

開機模式
- 自動：依目前啟動方式推斷（存在 /sys/firmware/efi 為 UEFI，否則為 BIOS/Legacy）。
- UEFI：寫入 FAT32 EFI 系統分割區（ESP，掛載於 /boot/efi 或 /boot），使用可攜兜底路徑 EFI/BOOT/BOOTX64.EFI。
- BIOS/Legacy：寫入磁碟 MBR。GPT 磁碟需要 1–2 MiB 的 bios_grub 分割區；確認後可在首分割區前空閒區自動建立（會修改分割區表）。

掃描其他系統按鈕
點擊「掃描其他系統」會在本機執行 os-prober，列出偵測到的 Windows / 其他 Linux，並在後續重建選單時啟用 os-prober。若未安裝，請先執行 pacman -S os-prober。

安全說明
程式拒絕選擇目前正在運作系統的 /、/boot、/boot/efi 分割區；不會變動 mkinitcpio、使用者權限、sudoers、網路或已安裝套件。暫不支援 LUKS 解鎖、Btrfs 子磁區自動發現、LVM、systemd-boot 與 Windows BCD。"

UBR_MSG["warning_disk_tool"]="確認前請用磁碟檢查工具（GParted / GNOME 磁碟 / lsblk -f）核對分割區具體名稱。"
UBR_MSG["field_root"]="根目錄 /"
UBR_MSG["field_esp"]="EFI 分割區 FAT32"
UBR_MSG["field_boot"]="獨立 /boot 分割區 選用"
UBR_MSG["field_home"]="獨立 /home 分割區 選用"
UBR_MSG["field_mode"]="開機模式"
UBR_MSG["field_action"]="操作"
UBR_MSG["field_cfg"]="啟動項目寫入位置"
UBR_MSG["field_scan"]="掃描其他系統"
UBR_MSG["field_help"]="詳細說明與警告"
UBR_MSG["none_option"]="不掛載"
UBR_MSG["btn_cancel"]="取消"
UBR_MSG["btn_start"]="開始修復"
UBR_MSG["btn_scan"]="掃描其他系統"
UBR_MSG["btn_help"]="查看詳細說明"

UBR_MSG["mode_auto"]="自動 - 依目前啟動方式推斷（建議）"
UBR_MSG["mode_uefi"]="UEFI - 寫入 ESP 的 EFI/BOOT/BOOTX64.EFI"
UBR_MSG["mode_bios"]="BIOS/Legacy - 寫入 MBR，GPT 磁碟需 bios_grub"

UBR_MSG["action_install"]="重裝 GRUB 開機載入器並重建選單（覆寫 ESP 或 MBR）"
UBR_MSG["action_menu"]="僅重建 GRUB 選單（不動開機載入器，補齊啟動項目）"
UBR_MSG["action_add"]="僅新增啟動項目（保留現有 GRUB 與選單，只追加一筆）"

UBR_MSG["cfg_host"]="目前系統的 /boot/grub/grub.cfg（可立即啟動另一顆硬碟）"
UBR_MSG["cfg_target"]="目標系統的 /boot/grub/grub.cfg（保留目標原選單）"

UBR_MSG["scan_title"]="掃描其他作業系統"
UBR_MSG["scan_running"]="正在本機執行 os-prober..."
UBR_MSG["scan_found"]="偵測到的其他系統："
UBR_MSG["scan_no_os"]="未偵測到其他系統。請確認硬碟已連接且已安裝 os-prober。"
UBR_MSG["scan_no_prober"]="本機未安裝 os-prober。請先執行 pacman -S os-prober，再點擊掃描。"
UBR_MSG["scan_popup_title"]="os-prober 掃描結果"
UBR_MSG["scan_status_yes"]="已掃描 - 重建選單時啟用 os-prober"
UBR_MSG["scan_status_no"]="未掃描 - 可點擊「掃描其他系統」"
UBR_MSG["scan_status_none"]="已掃描 - 未發現其他系統"

UBR_MSG["cli_title"]="通用啟動修復器 - 終端模式"
UBR_MSG["cli_pick_root"]="選擇根目錄 /"
UBR_MSG["cli_pick_esp"]="選擇 EFI 分割區（FAT32，UEFI 必選）"
UBR_MSG["cli_pick_boot"]="選擇獨立 /boot 分割區（選用）"
UBR_MSG["cli_pick_home"]="選擇獨立 /home 分割區（選用）"
UBR_MSG["cli_prompt_num"]="輸入編號或裝置路徑"
UBR_MSG["cli_required_mark"]="（必選）"
UBR_MSG["cli_action_prompt"]="操作 [1=重裝 GRUB 並重建選單 / 2=僅重建選單 / 3=僅新增啟動項目]（預設 1）"
UBR_MSG["cli_mode_prompt"]="開機模式 [auto/uefi/bios]（預設 auto）"
UBR_MSG["cli_cfg_prompt"]="啟動項目寫入位置 [1=目前系統 /boot/grub/grub.cfg / 2=目標系統 /boot/grub/grub.cfg]（預設 1）"
UBR_MSG["cli_scan_prompt"]="現在用 os-prober 掃描其他系統？[y/N]"

UBR_MSG["err_no_partitions"]="找不到可掛載分割區"
UBR_MSG["err_lsblk_missing"]="缺少 lsblk"
UBR_MSG["err_root_required"]="必須選擇根目錄"
UBR_MSG["err_dev_not_found"]="無法解析所選分割區"
UBR_MSG["err_not_block"]="不是區塊裝置"
UBR_MSG["err_already_mounted"]="%s 已掛載於 %s，請先卸載再繼續"
UBR_MSG["err_selection_failed"]="分割區選擇失敗"
UBR_MSG["err_mount_failed"]="掛載所選分割區失敗"
UBR_MSG["err_invalid_mode"]="無效的開機模式"
UBR_MSG["err_invalid_action"]="無效的操作"
UBR_MSG["err_invalid_ui"]="無效的 --ui"
UBR_MSG["err_invalid_cfg"]="無效的 --grub-cfg"
UBR_MSG["err_tool_missing"]="缺失（請安裝 util-linux 與 parted）"
UBR_MSG["err_no_chroot"]="找不到 arch-chroot 或 chroot"
UBR_MSG["err_lib_missing"]="找不到函式庫目錄"
UBR_MSG["err_root_priv_required"]="需要 root 權限；請用 sudo 或 pkexec 重新執行"
UBR_MSG["err_unknown_opt"]="未知參數（請參閱 --help）"
UBR_MSG["err_running_root"]="禁止把目前運作系統的 / 作為修復目標"
UBR_MSG["err_running_dev"]="拒絕操作：%s 是目前運作系統正在使用的分割區。請只選擇另一顆硬碟上的目標系統分割區。"
UBR_MSG["err_no_esp"]="未在 /boot/efi 或 /boot 找到 FAT32 ESP；請選擇 FAT32 格式 EFI 分割區"
UBR_MSG["err_no_disk"]="無法判定 BIOS 目標磁碟；請傳入 --disk /dev/sdX"
UBR_MSG["err_no_kernel"]="目標系統 /boot 中找不到核心或 initramfs，無法產生啟動項目。請改用重裝或重建選單操作，或檢查 /boot 分割區。"
UBR_MSG["err_no_grub_cfg"]="找不到 GRUB 選單檔"
UBR_MSG["err_entry_exists"]="%s 中已存在該根目錄 UUID 的 boot-repair 啟動項目，未重複新增"
UBR_MSG["err_cancelled"]="使用者已取消"
UBR_MSG["err_grub_mkconfig"]="grub-mkconfig 失敗"
UBR_MSG["err_no_prober_target"]="目標系統未安裝 os-prober（pacman -S os-prober 可偵測 Windows/其他 Linux）"
UBR_MSG["err_dry_root_guard"]="禁止把目前運作系統的 / 作為修復目標"

UBR_MSG["log_target_root"]="目標根目錄"
UBR_MSG["log_mode"]="開機模式"
UBR_MSG["log_esp"]="ESP"
UBR_MSG["log_bios_disk"]="BIOS 目標磁碟"
UBR_MSG["log_cfg_file"]="GRUB 選單檔"
UBR_MSG["log_done"]="完成"
UBR_MSG["log_dry_install_uefi"]="[dry-run] chroot: grub-install --target=x86_64-efi --efi-directory=<ESP> --removable --recheck"
UBR_MSG["log_dry_install_bios"]="[dry-run] chroot: grub-install --target=i386-pc --recheck <DISK>"
UBR_MSG["log_dry_menu"]="[dry-run] chroot: grub-mkconfig -o /boot/grub/grub.cfg"
UBR_MSG["log_dry_add"]="[dry-run] 追加 menuentry 到"
UBR_MSG["log_added_entry"]="已將啟動項目追加至 %s（備份：%s）"

UBR_MSG["confirm_uefi"]="重裝 UEFI GRUB 到 %s？將覆寫 EFI/BOOT/BOOTX64.EFI。"
UBR_MSG["confirm_bios"]="重裝 BIOS GRUB 到 %s？將覆寫 MBR / BIOS Boot Partition。"
UBR_MSG["confirm_same_disk"]="目標磁碟 %s 與目前運作系統同顆，覆寫 MBR 可能影響目前系統啟動。確定繼續？"
UBR_MSG["confirm_bios_grub"]="GPT 磁碟 %s 缺少 bios_grub 分割區，是否在第一分割區前空閒區建立？這會修改分割區表。"
UBR_MSG["confirm_add"]="為 %s 向 %s 追加新啟動項目？現有 GRUB 與選單項目保持不變，並會先建立備份。"

UBR_MSG["info_install_done"]="GRUB 開機載入器與啟動選單已修復完成，可重新開機驗證。"
UBR_MSG["info_menu_done"]="已重建 /boot/grub/grub.cfg（未覆寫 EFI/MBR 開機檔），可重新開機驗證。"
UBR_MSG["info_add_done"]="已向 GRUB 選單追加新啟動項目，原有項目保持不變，可重新開機驗證。"

UBR_MSG["usage_header"]="用法：%s [選項]"
UBR_MSG["usage_desc"]="預設（不含 --root）：開啟分割區選擇介面，自動掛載所選分割區，修復 GRUB，結束時自動卸載。"
UBR_MSG["usage_options"]="  --root DIR       使用已掛載的目標根目錄（略過分割區選擇 UI）
  --esp DEV        配合 --root，將 ESP 掛載至 --root/boot/efi
  --boot DEV       配合 --root，將 /boot 掛載至 --root/boot
  --home DEV       配合 --root，將 /home 掛載至 --root/home
  --mode MODE      auto | uefi | bios（覆蓋介面選擇）
  --action ACTION  install | menu | add（add 僅追加啟動項目）
  --grub-cfg FILE  add 操作追加至的 grub.cfg（預設目前系統 /boot/grub/grub.cfg）
  --disk DEV       BIOS 模式目標磁碟（預設由根分割區推導）
  --ui BACKEND     auto | yad | zenity | cli
  --lang LANG      介面語言：en | zh_CN | zh_TW（預設隨系統語言）
  --yes            略過確認對話框
  --dry-run        只印出計畫，不掛載也不寫入
  -h, --help       顯示說明"
UBR_MSG["usage_footer"]="可從任意 Linux 環境執行，自動透過 pkexec 或 sudo 提權。
禁止修改目前運作系統自身的 /、/boot、/boot/efi 分割區。
圖形介面需要：pacman -S yad（或 zenity）。"

UBR_MSG["inline_mode"]="開機模式 - 自動：依目前啟動方式推斷（建議）；UEFI：寫入 ESP 的 EFI/BOOT/BOOTX64.EFI\nBIOS/Legacy：寫入磁碟 MBR，GPT 磁碟需 bios_grub 分割區（會修改分割區表）。"
UBR_MSG["inline_action"]="操作 - 重裝 GRUB 開機載入器並重建選單：覆寫 ESP/MBR；僅重建選單：不動開機載入器，依範本重建\n僅新增啟動項目：不動現有 GRUB 與選單，只追加一筆 menuentry。"
UBR_MSG["inline_action2"]="底部按鈕說明 - 「覆蓋修復（選擇 EFI）」執行上方所選的安裝/重建操作；「新增修復（選擇 EFI）」不動現有 GRUB，只追加啟動項目。"
UBR_MSG["inline_cfg"]="啟動項目寫入位置 - 僅「新增啟動項目」生效：目前系統 = 本機 /boot/grub/grub.cfg（可立即啟動另一顆硬碟）\n目標系統 = 掛載系統的 /boot/grub/grub.cfg。"
UBR_MSG["inline_help"]="詳細說明與警告 - 點擊下方按鈕查看三種操作區別、覆寫風險、分割區名稱確認方法與安全邊界。"
UBR_MSG["btn_overwrite"]="覆蓋修復（選擇 EFI）"
UBR_MSG["btn_add"]="新增修復（選擇 EFI）"
UBR_MSG["err_efi_required"]="UEFI 模式需先選擇 EFI 分割區（FAT32），請從上方 EFI 分割區下拉框中選擇。"

UBR_MSG["log_target_distro"]="目標系統：%s（%s）"
UBR_MSG["warn_secure_boot"]="本機已啟用 Secure Boot。Ubuntu/Debian 目標若寫入未簽名的 BOOTX64.EFI 可能被韌體拒絕；如 ESP 上存在已簽名 shim 將優先使用。"
