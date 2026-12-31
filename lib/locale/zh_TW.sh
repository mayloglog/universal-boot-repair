# Traditional Chinese message catalog for universal-boot-repair.

UBR_MSG["app_name"]="通用啟動修復器"
UBR_MSG["form_title"]="通用啟動修復器 · 分割區選擇與修復"
UBR_MSG["intro"]="軟體功能：掛載另一顆硬碟上的 Linux，選擇 EFI、根目錄 /、獨立 /boot 與 /home，即可重裝 GRUB、重建選單或僅新增啟動項目；支援 Live ISO 與任意 Linux，並保護目前運作系統。
重要警告：部分操作會覆寫 EFI/BOOT/BOOTX64.EFI 或磁碟 MBR，選錯分割區可能導致無法啟動，請先備份重要資料。
分割區名稱確認：請先用磁碟檢查工具（GParted / GNOME 磁碟 / lsblk -f）核對裝置名稱、檔案系統與標籤。
EFI 資訊框與啟動順序：左側按 BootOrder 列出本機 UEFI 啟動項目（唯讀），底部「上移/下移/設為預設/超時時間/更新 GRUB」呼叫 efibootmgr 與原生 GRUB 命令管理本機啟動順序與選單；「檢視 EFI 既有系統」可查看 EFI 分割區內的系統啟動項目與屬性。"

UBR_MSG["help_title"]="操作與開機模式詳細說明及警告"
UBR_MSG["help_lines"]="三種操作
1. 重裝 GRUB 開機載入器並重建選單：執行 GRUB 開機載入器安裝命令（覆寫 EFI/BOOT/BOOTX64.EFI 或磁碟 MBR），再重新產生 grub.cfg。適用於 GRUB 本身損毀或遺失的情況。
2. 僅重建 GRUB 選單：不執行 GRUB 開機載入器安裝命令，不覆寫 EFI 開機檔與 MBR；依 /etc/grub.d 範本重新產生 grub.cfg，保留原有自動產生的項目並補齊其他系統。手動直接寫入 grub.cfg 的自訂項目會遺失。
3. 僅新增啟動項目：完全不動現有 GRUB 開機載入器與已有選單內容，只在指定的 grub.cfg 末尾追加一筆新 menuentry（追加前自動備份原檔）。適合 GRUB 已能正常啟動、只需補一筆其他 Linux 啟動項目的情境。

開機模式
- 自動：依目前啟動方式推斷（存在 /sys/firmware/efi 為 UEFI，否則為 BIOS/Legacy）。
- UEFI：寫入 FAT32 EFI 系統分割區（ESP，掛載於 /boot/efi 或 /boot），使用可攜兜底路徑 EFI/BOOT/BOOTX64.EFI。
- BIOS/Legacy：寫入磁碟 MBR。GPT 磁碟需要 1–2 MiB 的 bios_grub 分割區；確認後可在首分割區前空閒區自動建立（會修改分割區表）。

掃描其他系統按鈕
點擊「掃描其他系統」會在本機執行 os-prober，列出偵測到的 Windows / 其他 Linux，並在後續重建選單時啟用 os-prober。若未安裝，請先執行 pacman -S os-prober。

EFI 既有系統資訊框（唯讀）
主視窗左側常駐顯示自動偵測的 EFI 分割區中既有啟動項目（Windows Boot Manager、GRUB、shim、systemd-boot、UEFI 兜底 BOOTX64.EFI、BCD 選單標題及韌體啟動項目）。點擊表單底部的「檢視 EFI 既有系統」可再次列出或切換 EFI 分割區，選取項目後按「屬性詳情」可檢視啟動裝置、啟動分割區、GUID、啟動檔案與系統路徑。全程唯讀，不會修改 EFI 分割區。

UEFI 啟動順序與 GRUB 管理（BOOTICE 風格）
底部「上移 / 下移 / 設為預設 / 超時時間」透過原生 efibootmgr 修改本機韌體 BootOrder 與 Timeout，「更新 GRUB」呼叫本機 update-grub / grub-mkconfig / grub2-mkconfig 重建選單。這些按鈕只作用於目前運作的本機系統（與跨碟修復不同），執行前請確認本機開機正常；非 UEFI 或未安裝 efibootmgr 時會給出明確提示。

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

UBR_MSG["cfg_host"]="目前系統的 grub.cfg（可立即啟動另一顆硬碟）"
UBR_MSG["cfg_target"]="目標系統的 grub.cfg（保留目標原選單）"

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
UBR_MSG["cli_cfg_prompt"]="啟動項目寫入位置 [1=目前系統 grub.cfg / 2=目標系統 grub.cfg]（預設 1）"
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
UBR_MSG["err_no_platform"]="缺少目標發行版對應的平台適配檔"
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
UBR_MSG["err_grub_mkconfig"]="GRUB 選單重建失敗"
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
UBR_MSG["log_dry_menu"]="[dry-run] chroot: 重建 GRUB 選單"
UBR_MSG["log_dry_add"]="[dry-run] 追加 menuentry 到"
UBR_MSG["log_added_entry"]="已將啟動項目追加至 %s（備份：%s）"

UBR_MSG["confirm_uefi"]="重裝 UEFI GRUB 到 %s？將覆寫 EFI/BOOT/BOOTX64.EFI。"
UBR_MSG["confirm_bios"]="重裝 BIOS GRUB 到 %s？將覆寫 MBR / BIOS Boot Partition。"
UBR_MSG["confirm_same_disk"]="目標磁碟 %s 與目前運作系統同顆，覆寫 MBR 可能影響目前系統啟動。確定繼續？"
UBR_MSG["confirm_bios_grub"]="GPT 磁碟 %s 缺少 bios_grub 分割區，是否在第一分割區前空閒區建立？這會修改分割區表。"
UBR_MSG["confirm_add"]="為 %s 向 %s 追加新啟動項目？現有 GRUB 與選單項目保持不變，並會先建立備份。"
UBR_MSG["warn_running"]="警告：目標為目前運作系統自身的 EFI/GRUB，變更將直接作用於本機。"
UBR_MSG["confirm_running"]="你選擇了目前運作系統自身的 EFI/GRUB。修改失敗可能導致本機無法啟動，請務必先備份 ESP 與 GRUB 設定。確定繼續？"

UBR_MSG["info_install_done"]="GRUB 開機載入器與啟動選單已修復完成，可重新開機驗證。"
UBR_MSG["info_menu_done"]="已重建 grub.cfg（未覆寫 EFI/MBR 開機檔），可重新開機驗證。"
UBR_MSG["info_add_done"]="已向 GRUB 選單追加新啟動項目，原有項目保持不變，可重新開機驗證。"

UBR_MSG["usage_header"]="用法：%s [選項]"
UBR_MSG["usage_desc"]="預設（不含 --root）：開啟分割區選擇介面，自動掛載所選分割區，修復 GRUB，結束時自動卸載。"
UBR_MSG["usage_options"]="  --root DIR       使用已掛載的目標根目錄（略過分割區選擇 UI）
  --esp DEV        配合 --root，將 ESP 掛載至 --root/boot/efi
  --boot DEV       配合 --root，將 /boot 掛載至 --root/boot
  --home DEV       配合 --root，將 /home 掛載至 --root/home
  --mode MODE      auto | uefi | bios（覆蓋介面選擇）
  --action ACTION  install | menu | add（add 僅追加啟動項目）
  --grub-cfg FILE  add 操作追加至的 grub.cfg（預設目前系統 grub.cfg）
  --disk DEV       BIOS 模式目標磁碟（預設由根分割區推導）
  --ui BACKEND     auto | gtk | cli
  --lang LANG      介面語言：en | zh_CN | zh_TW（預設隨系統語言）
  --yes            略過確認對話框
  --allow-running  允許直接修復目前運作系統自身的 EFI/GRUB（--root /），略過額外警告確認
  --dry-run        只印出計畫，不掛載也不寫入
  -h, --help       顯示說明"
UBR_MSG["usage_footer"]="可從任意 Linux 環境執行，自動透過 pkexec 或 sudo 提權。
既可修復本機 EFI/GRUB，也可修復其它顆磁碟上的目標系統；操作本機前會額外確認。
圖形介面需要 PyGObject + GTK3（Arch：python-gobject gtk3；Debian：python3-gi gir1.2-gtk-3.0；Fedora：python3-gobject gtk3）。"

UBR_MSG["inline_mode"]="開機模式 - 自動：依目前啟動方式推斷（建議）；UEFI：寫入 ESP 的 EFI/BOOT/BOOTX64.EFI\nBIOS/Legacy：寫入磁碟 MBR，GPT 磁碟需 bios_grub 分割區（會修改分割區表）。"
UBR_MSG["inline_action"]="操作 - 重裝 GRUB 開機載入器並重建選單：覆寫 ESP/MBR；僅重建選單：不動開機載入器，依範本重建\n僅新增啟動項目：不動現有 GRUB 與選單，只追加一筆 menuentry。"
UBR_MSG["inline_action2"]="底部按鈕說明 - 已移除風險較高的「覆蓋修復」；「新增修復（選擇 EFI）」不動現有 GRUB，只追加啟動項目。安裝/重建操作僅可透過命令列 --action 使用。"
UBR_MSG["inline_cfg"]="啟動項目寫入位置 - 僅「新增啟動項目」生效：目前系統 = 本機 grub.cfg（可立即啟動另一顆硬碟）\n目標系統 = 掛載系統的 grub.cfg。"
UBR_MSG["inline_help"]="詳細說明與警告 - 點擊下方按鈕查看三種操作區別、覆寫風險、分割區名稱確認方法與安全邊界。"
UBR_MSG["btn_overwrite"]="覆蓋修復（選擇 EFI）"
UBR_MSG["btn_add"]="新增修復（選擇 EFI）"
UBR_MSG["err_efi_required"]="UEFI 模式需先選擇 EFI 分割區（FAT32），請從上方 EFI 分割區下拉框中選擇。"

UBR_MSG["log_target_distro"]="目標系統：%s（%s）"
UBR_MSG["warn_secure_boot"]="本機已啟用 Secure Boot。Ubuntu/Debian 目標若寫入未簽名的 BOOTX64.EFI 可能被韌體拒絕；如 ESP 上存在已簽名 shim 將優先使用。"

# EFI 既有系統資訊框（唯讀，類似 BOOTICE 的清單 + 屬性配置）
UBR_MSG["btn_efi_entries"]="檢視 EFI 既有系統"
UBR_MSG["efi_title"]="EFI 分割區既有啟動項目"
UBR_MSG["efi_part_summary"]="裝置：%s | 大小：%s | 檔案系統：%s | UUID：%s | 磁碟：%s"
UBR_MSG["efi_col_title"]="啟動項目"
UBR_MSG["efi_col_type"]="類型"
UBR_MSG["efi_col_file"]="啟動檔案"
UBR_MSG["efi_col_part"]="分割區 / GUID"
UBR_MSG["efi_btn_props"]="屬性詳情"
UBR_MSG["efi_btn_back"]="返回清單"
UBR_MSG["efi_prop_window"]="啟動項目屬性"
UBR_MSG["efi_prop_device"]="啟動裝置"
UBR_MSG["efi_prop_partition"]="啟動分割區"
UBR_MSG["efi_prop_devfile"]="裝置檔案"
UBR_MSG["efi_prop_guid"]="GUID"
UBR_MSG["efi_prop_title"]="選單標題"
UBR_MSG["efi_prop_file"]="啟動檔案"
UBR_MSG["efi_prop_path"]="系統路徑"
UBR_MSG["efi_prop_type"]="系統類型"
UBR_MSG["efi_prop_note"]="備註"
UBR_MSG["efi_no_dev"]="尚未選擇 EFI 分割區（%s），請先選擇 FAT32 格式的 EFI 分割區。"
UBR_MSG["efi_scan_failed"]="無法讀取 %s 中的啟動項目（唯讀掛載失敗）。"
UBR_MSG["efi_no_entries"]="該 EFI 分割區中未發現啟動項目。\n%s"
UBR_MSG["efi_view_prompt"]="是否檢視所選 EFI 分割區中既有的系統？"

# BOOTICE-style UEFI boot order / GRUB management (native commands)
UBR_MSG["btn_close"]="關閉"
UBR_MSG["btn_ok"]="確定"
UBR_MSG["efi_bm_title"]="UEFI 啟動項與 GRUB 管理"
UBR_MSG["efi_bm_up"]="↑"
UBR_MSG["efi_bm_down"]="↓"
UBR_MSG["efi_bm_default"]="預設"
UBR_MSG["efi_bm_timeout"]="逾時"
UBR_MSG["efi_bm_update_grub"]="更新 GRUB/EFI"
UBR_MSG["efi_tab_uefi"]="UEFI"
UBR_MSG["efi_tab_grub"]="GRUB"
UBR_MSG["efi_tab_active"]="● %s"
UBR_MSG["efi_grub_title"]="GRUB 啟動選單"
UBR_MSG["efi_grub_no_cfg"]="找不到 grub.cfg"
UBR_MSG["efi_grub_entry_tag"]="GRUB"
UBR_MSG["efi_grub_timeout_title"]="設定 GRUB 選單逾時（待固化）"
UBR_MSG["efi_grub_timeout_prompt"]="目前逾時：%s 秒。請輸入新的逾時秒數（0 = 不等待），按「更新 GRUB/EFI」後生效："
UBR_MSG["efi_bm_default_tag"]="預設"
UBR_MSG["efi_bm_timeout_title"]="設定 UEFI 啟動選單逾時（待固化）"
UBR_MSG["efi_bm_timeout_prompt"]="目前逾時：%s 秒。請輸入新的逾時秒數（0 = 不等待），按「更新 GRUB/EFI」後生效："
UBR_MSG["efi_bm_ok"]="操作完成：%s\n%s"
UBR_MSG["efi_bm_fail"]="操作失敗：%s\n%s"
UBR_MSG["efi_bm_no_selection"]="請先在左側清單中選取一個啟動項目。"
UBR_MSG["efi_bm_not_efi"]="目前系統不是 UEFI 啟動，無法管理韌體啟動順序。"
UBR_MSG["efi_bm_no_tool"]="缺少 efibootmgr，請先安裝（apt install efibootmgr / pacman -S efibootmgr / dnf install efibootmgr）。"
UBR_MSG["efi_bm_read_failed"]="無法透過 efibootmgr 讀取 UEFI 啟動項目。"
UBR_MSG["efi_bm_write_failed"]="寫入 UEFI 韌體啟動設定失敗（efibootmgr）。"
UBR_MSG["efi_bm_not_in_order"]="啟動項目 %s 不在目前 BootOrder 中。"
UBR_MSG["efi_bm_boundary"]="已位於啟動順序的首位或末位，無法繼續移動。"
UBR_MSG["efi_bm_bad_timeout"]="逾時秒數無效：%s（應為 0-65535 的整數）。"
UBR_MSG["efi_bm_no_grub"]="未找到 update-grub / grub2-mkconfig / grub-mkconfig。"
UBR_MSG["efi_bm_staged_order"]="已暫存啟動順序：%s\n按「更新 GRUB/EFI」後固化生效。"
UBR_MSG["efi_bm_staged_default"]="已暫存預設啟動項目：%s\n按「更新 GRUB/EFI」後固化生效。"
UBR_MSG["efi_bm_staged_timeout"]="已暫存逾時：%s 秒\n按「更新 GRUB/EFI」後固化生效。"
UBR_MSG["efi_bm_no_pending"]="沒有待固化的變更。"
UBR_MSG["efi_bm_committed_order"]="已固化啟動順序：%s"
UBR_MSG["efi_bm_committed_timeout"]="已固化逾時：%s 秒"
UBR_MSG["efi_bm_hide_menu"]="隱藏 GRUB 選單"
UBR_MSG["efi_bm_staged_hidden_on"]="已暫存：隱藏 GRUB 選單，點擊「更新 GRUB/EFI」後生效"
UBR_MSG["efi_bm_staged_hidden_off"]="已暫存：顯示 GRUB 選單，點擊「更新 GRUB/EFI」後生效"
UBR_MSG["efi_bm_committed_hidden_hide"]="GRUB 選單：隱藏（開機按住 Shift 可顯示）"
UBR_MSG["efi_bm_committed_hidden_show"]="GRUB 選單：顯示"
UBR_MSG["efi_bm_local_nvram_pending"]="提示：本機 UEFI NVRAM 仍有待固化變更，請切回 UEFI 檢視點擊「更新 GRUB/EFI」使其生效。"
UBR_MSG["efi_bm_commit_title"]="更新 GRUB/EFI"
UBR_MSG["efi_bm_commit_ok"]="GRUB 與 EFI 變更已固化：\n%s"
UBR_MSG["efi_bm_commit_fail"]="固化失敗：\n%s"
UBR_MSG["efi_bm_only_uefi"]="目前檢視無法執行此操作，請先選取一個啟動項目。"
UBR_MSG["btn_pick_esp"]="選擇 EFI 分割區"
UBR_MSG["efi_pick_title"]="選擇目標 EFI 分割區"
UBR_MSG["efi_pick_prompt"]="請選擇要管理的 EFI 分割區（可檢視並編輯其它硬碟上的 EFI 啟動選單）："
UBR_MSG["efi_pick_none"]="找不到可選的 FAT/FAT32 EFI 分割區。"
UBR_MSG["efi_pick_current"]="目前目標：%s"
UBR_MSG["efi_pick_reset"]="還原本機"
UBR_MSG["efi_esp_not_found"]="EFI 分割區不可用：%s"
UBR_MSG["efi_esp_readonly"]="EFI 分割區 %s 已唯讀掛載於 %s，無法寫入。"
UBR_MSG["efi_esp_mount_failed"]="無法以讀寫方式掛載 EFI 分割區 %s。"
UBR_MSG["efi_grub_detail_title"]="GRUB 啟動項目詳情與編輯"
UBR_MSG["efi_grub_detail_config"]="設定檔：%s（行 %s-%s）"
UBR_MSG["efi_grub_detail_name"]="選單標題"
UBR_MSG["efi_grub_detail_linux"]="linux 行（核心與參數）"
UBR_MSG["efi_grub_detail_initrd"]="initrd 行"
UBR_MSG["efi_grub_detail_extra"]="其它選單語句（GRUB 語法，可留空）"
UBR_MSG["efi_grub_detail_saved"]="已儲存啟動項目：%s"
UBR_MSG["efi_grub_detail_failed"]="儲存啟動項目失敗：%s"
UBR_MSG["efi_grub_detail_no_cfg"]="找不到可編輯的 GRUB 設定檔。"
UBR_MSG["efi_detail_title"]="UEFI 啟動項目詳情"
UBR_MSG["efi_detail_body"]="啟動編號：%s
名稱：%s
狀態：%s
裝置路徑：%s

UEFI 韌體啟動項目保存在本機 NVRAM 中，可用底部工具列調整順序與逾時。"
UBR_MSG["efi_bm_edit"]="編輯啟動項目"
UBR_MSG["efi_bm_delete"]="刪除"
UBR_MSG["efi_bm_delete_title"]="刪除啟動項目"
UBR_MSG["efi_bm_delete_prompt"]="確定刪除「%s」嗎？\n需要點擊更新GRUB/EFI才生效，點擊取消即可恢復。"
UBR_MSG["efi_bm_staged_delete"]="已標記待刪除：%s\n需要點擊更新GRUB/EFI才生效，點擊取消即可恢復。"
UBR_MSG["efi_bm_deleted_tag"]="待刪除"
UBR_MSG["efi_bm_restored"]="已恢復：%s"
UBR_MSG["efi_bm_deleted"]="已刪除：%s"
UBR_MSG["efi_bm_delete_failed"]="刪除啟動項目失敗：%s"
UBR_MSG["efi_bm_no_delete"]="至少保留一個啟動項目，不能全部刪除。"
UBR_MSG["btn_backup"]="備份 GRUB/EFI"
UBR_MSG["btn_restore"]="還原 GRUB/EFI"
UBR_MSG["backup_title"]="備份 GRUB/EFI"
UBR_MSG["backup_restore_title"]="還原 GRUB/EFI"
UBR_MSG["backup_default_name"]="boot-repair-backup.tar.gz"
UBR_MSG["backup_no_path"]="未指定備份檔案路徑。"
UBR_MSG["backup_write_failed"]="寫入備份檔案失敗：%s"
UBR_MSG["backup_no_file"]="備份檔案不存在：%s"
UBR_MSG["backup_bad_file"]="不是有效的啟動修復器備份檔（缺少 manifest）。"
UBR_MSG["backup_ok"]="備份已完成：%s\n包含 EFI 分割區引導檔案、UEFI 韌體啟動項目與 GRUB 設定。"
UBR_MSG["backup_inspect_created"]="備份時間：%s"
UBR_MSG["backup_inspect_target"]="目標：%s；EFI 分割區：%s（PARTUUID %s）"
UBR_MSG["backup_inspect_counts"]="UEFI 韌體啟動項目：%s 項；GRUB 設定檔：%s 個"
UBR_MSG["backup_inspect_order"]="BootOrder：%s；Timeout：%s"
UBR_MSG["backup_restore_prompt"]="將從備份還原 EFI 引導檔案、UEFI 韌體啟動項目與 GRUB 設定：\n\n%s\n\n目前檔案會先另存為 .ubr-bak。是否繼續？"
UBR_MSG["backup_restore_ok"]="還原已完成：\n%s\n請重新啟動以驗證啟動項目。"
UBR_MSG["backup_restored_file"]="已還原：%s"
UBR_MSG["backup_restore_failed"]="還原失敗：%s"
UBR_MSG["backup_no_efi"]="目前系統非 UEFI，略過韌體啟動項目還原。"
UBR_MSG["backup_nvram_created"]="已重建韌體啟動項目：%s"
UBR_MSG["backup_nvram_failed"]="重建韌體啟動項目失敗：%s"
UBR_MSG["backup_nvram_skipped"]="略過無法自動重建的韌體啟動項目：%s"
UBR_MSG["backup_nvram_order"]="已還原 BootOrder：%s"
UBR_MSG["backup_nvram_timeout"]="已還原 Timeout：%s 秒"
UBR_MSG["backup_restored_efi_count"]="已還原 EFI 引導檔案：%s 個"

UBR_MSG["efi_bm_disable_esp_title"]="刪除 UEFI 啟動項目"
UBR_MSG["efi_bm_disable_esp_prompt"]="部分主機板開機時會重新掃描 EFI 分割區，使剛刪除的啟動項目再次出現。\n建議同時將對應的 EFI 引導檔案備份並移出 EFI 分割區，再刪除 NVRAM 啟動項目。"
UBR_MSG["efi_bm_disable_esp_check"]="同時備份並停用 EFI 分割區中的引導檔案（防止重開機後重建）"
UBR_MSG["efi_bm_disable_esp_dir"]="備份目錄"
UBR_MSG["efi_bm_disable_esp_browse"]="瀏覽..."
UBR_MSG["efi_bm_disable_esp_need_dir"]="請選擇一個位於 EFI 分割區之外、已存在且可寫入的備份目錄。"
UBR_MSG["efi_bm_disable_esp_failed"]="停用 EFI 分割區引導檔案失敗：\n%s"
UBR_MSG["efi_disable_bad_args"]="用法：efi-disable.sh --backup-dir 目錄 --bootnum BootXXXX ..."
UBR_MSG["efi_disable_bad_dir"]="備份目錄不存在或不可寫入：%s"
UBR_MSG["efi_disable_no_blkid"]="需要 blkid 才能定位 EFI 分割區"
UBR_MSG["efi_disable_no_sha256"]="需要 sha256sum 才能校驗備份"
UBR_MSG["efi_disable_in_esp"]="備份目錄不能位於 EFI 分割區內"
UBR_MSG["efi_disable_no_match"]="無法從所選啟動項目解析出 EFI 引導檔案路徑"
UBR_MSG["efi_disable_esp_mount"]="無法定位或掛載 EFI 分割區（UUID %s）"
UBR_MSG["efi_disable_nothing"]="未找到需要停用的 EFI 分割區引導檔案"
UBR_MSG["efi_disable_no_space"]="備份目錄可用空間不足：%s"
UBR_MSG["efi_disable_copy_failed"]="備份失敗：%s"
UBR_MSG["efi_disable_verify_failed"]="備份校驗失敗：%s"
UBR_MSG["efi_disable_done"]="已停用 %s 個 EFI 分割區引導檔案，備份儲存至 %s"
