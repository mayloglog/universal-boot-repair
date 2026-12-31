#!/bin/bash
# Partition discovery, localized interactive selection (GTK3 / CLI)
# and mount management for universal-boot-repair.
#
# Outputs (global variables consumed by boot-repair.sh):
#   SEL_ROOT      device for "/"          (required)
#   SEL_ESP       device for "/boot/efi"  (optional, FAT32)
#   SEL_BOOT      device for "/boot"      (optional)
#   SEL_HOME      device for "/home"      (optional)
#   SEL_MODE      auto | uefi | bios
#   SEL_ACTION    install | menu | add
#   SEL_CFG       host | target           (where "add" appends the menuentry)
#   SEL_OSPROBER  0 | 1
#   MOUNTED_LIST  array of mount points created by mount_target(), in order

PART_DEVICES=()
PART_LABELS=()
MOUNTED_LIST=()

SEL_ROOT=""
SEL_ESP=""
SEL_BOOT=""
SEL_HOME=""
SEL_MODE="auto"
SEL_ACTION="install"
SEL_CFG="host"
SEL_OSPROBER=1

_UI_LIB_DIR="${LIB_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
# shellcheck source=ui-helper.sh
source "$_UI_LIB_DIR/ui-helper.sh"
UBR_SCAN_STATE="${UBR_SCAN_STATE:-/tmp/boot-repair-scan-${UID}.state}"
UBR_ESP_STATE="${UBR_ESP_STATE:-/tmp/boot-repair-esp-${UID}.state}"
export UBR_SCAN_STATE UBR_ESP_STATE

# Extract one key="value" field from a `lsblk -P` line without eval.
_lsblk_field() {
    local line="$1" key="$2"
    if [[ "$line" =~ (^|[[:space:]])${key}=\"([^\"]*)\" ]]; then
        printf '%s' "${BASH_REMATCH[2]}"
    fi
}

# Populate PART_DEVICES / PART_LABELS with mountable partitions.
scan_partitions() {
    local line name size fstype label mnt type dev desc
    PART_DEVICES=()
    PART_LABELS=()
    command -v lsblk >/dev/null || { echo "$(tr err_lsblk_missing)" >&2; return 1; }
    while IFS= read -r line; do
        name="$(_lsblk_field "$line" NAME)"
        type="$(_lsblk_field "$line" TYPE)"
        fstype="$(_lsblk_field "$line" FSTYPE)"
        size="$(_lsblk_field "$line" SIZE)"
        label="$(_lsblk_field "$line" LABEL)"
        mnt="$(_lsblk_field "$line" MOUNTPOINT)"
        [[ "$type" == "part" ]] || continue
        [[ -n "$fstype" && "$fstype" != "swap" ]] || continue
        if [[ "$name" == /dev/* ]]; then dev="$name"; else dev="/dev/$name"; fi
        # Keep descriptions free of shell/message delimiters.
        label="${label//[|!\']/}"
        desc="${dev}  ${size}  ${fstype}"
        [[ -n "$label" ]] && desc="${desc}  [${label}]"
        [[ -n "$mnt" ]] && desc="${desc}  (mounted: ${mnt})"
        PART_DEVICES+=("$dev")
        PART_LABELS+=("$desc")
    done < <(lsblk -P -o NAME,TYPE,FSTYPE,SIZE,LABEL,MOUNTPOINT 2>/dev/null)
    (( ${#PART_DEVICES[@]} > 0 )) || { echo "$(tr err_no_partitions)" >&2; return 1; }
}

# Map a user-selected description back to its device path.
_dev_from_desc() {
    local desc="$1" i
    [[ -n "$desc" && "$desc" != "$(tr none_option)" ]] || return 0
    for ((i = 0; i < ${#PART_LABELS[@]}; i++)); do
        if [[ "${PART_LABELS[$i]}" == "$desc" ]]; then
            printf '%s\n' "${PART_DEVICES[$i]}"
            return 0
        fi
    done
    # Also accept a raw device path typed in a CLI prompt.
    if [[ -b "$desc" ]]; then
        printf '%s\n' "$desc"
        return 0
    fi
    return 1
}

# Read scan button state set by ui-dialogs.sh --scan.
_apply_scan_state() {
    local count
    if [[ -f "$UBR_SCAN_STATE" ]]; then
        count="$(<"$UBR_SCAN_STATE")"
        [[ "$count" =~ ^[0-9]+$ ]] || count=0
        (( count > 0 )) && SEL_OSPROBER=1 || SEL_OSPROBER=0
    fi
}

# Turn a catalog line (with literal \n break points) into an inline LBL text.
_inline_label() {
    local t
    t="$(tr "$1")"
    t="${t//\\n/$'\n'}"
    printf '%s' "$t"
}

# EFI partition selected for cross-disk GRUB inspection/editing (empty = host).
_efi_target_dev() {
    local dev=""
    [[ -f "$UBR_ESP_STATE" ]] && dev="$(<"$UBR_ESP_STATE")"
    [[ -b "$dev" ]] && printf '%s' "$dev"
}

# Pick the ESP most likely to hold the system boot loader: mounted /boot/efi,
# GPT "EFI system partition" label, then the first FAT candidate.
_default_efi_dev() {
    local dev="" ft partlabel i
    dev="$(_efi_target_dev)"
    [[ -n "$dev" ]] && { printf '%s' "$dev"; return 0; }
    for ((i = 0; i < ${#PART_DEVICES[@]}; i++)); do
        ft="$(lsblk -n -o FSTYPE "${PART_DEVICES[$i]}" 2>/dev/null || true)"
        case "$ft" in
            vfat|fat*|msdos)
                partlabel="$(lsblk -n -o PARTLABEL "${PART_DEVICES[$i]}" 2>/dev/null || true)"
                if [[ "${PART_LABELS[$i]}" == *"(mounted: /boot/efi)"* || \
                      "${PART_LABELS[$i]}" == *"[ESP"* || \
                      "$partlabel" == *"EFI system"* || "$partlabel" == *"EFI System"* ]]; then
                    printf '%s' "${PART_DEVICES[$i]}"
                    return 0
                fi
                [[ -n "$dev" ]] || dev="${PART_DEVICES[$i]}" ;;
        esac
    done
    printf '%s' "$dev"
}

# Build a read-only BOOTICE-style boot entry list for the left pane.
# LEFT_MODE=uefi: native UEFI firmware entries in effective BootOrder order;
# LEFT_MODE=grub: GRUB menuentry titles from the host grub.cfg.
# Fallback on BIOS / systems without efibootmgr: read-only ESP file scan.
# Row layout: one label per row (BootXXXX and default tag are embedded in the label).
LEFT_MODE="uefi"
LEFT_PANE_ARGS=()
LEFT_PANE_SUMMARY=""
left_pane_init_done=0
_build_efi_pane() {
    local tmp="$1" mode="${2:-uefi}" efi_dev="" ft i title type _rest k v num active path
    LEFT_PANE_ARGS=()
    LEFT_PANE_SUMMARY=""
    left_pane_init_done=0
    efi_dev="$(_default_efi_dev)"
    if [[ -n "$efi_dev" ]] && "$_UI_LIB_DIR/efi-scan.sh" "$efi_dev" "$tmp/entries.tsv" "$tmp/part.txt" 2>/dev/null; then
        local -A PI=()
        while IFS='=' read -r k v; do
            [[ -n "$k" ]] && PI["$k"]="$v"
        done < "$tmp/part.txt"
        LEFT_PANE_SUMMARY="$(trf efi_part_summary \
            "${PI[DEV]:-?}" "${PI[SIZE]:-?}" "${PI[FSTYPE]:-?}" \
            "${PI[UUID]:-?}" "${PI[DISK_INFO]:-?}")"
        left_pane_init_done=1
    fi
    if [[ "$mode" == "grub" ]]; then
        while IFS=$'\t' read -r title is_default deleted; do
            [[ -n "$title" ]] || continue
            local label
            label="$(tr efi_grub_entry_tag) · ${title}"
            [[ "$is_default" == "1" && "$deleted" != "1" ]] && \
                label="${label} · $(tr efi_bm_default_tag)"
            [[ "$deleted" == "1" ]] && label="${label} · $(tr efi_bm_deleted_tag)"
            LEFT_PANE_ARGS+=("$label")
        done < <(UBR_ESP_DEV="$(_efi_target_dev)" "$_UI_LIB_DIR/grub-menu.sh" list-tsv 2>/dev/null)
        return 0
    fi
    # UEFI firmware entries (BOOTICE-style), ordered by effective BootOrder.
    # BootXXXX and the default marker are shown in the same row so long
    # titles cannot push a second column out of the narrow left pane.
    if [[ -d /sys/firmware/efi ]] && command -v efibootmgr >/dev/null 2>&1; then
        local idx=0 label
        while IFS=$'\t' read -r num title active path deleted; do
            [[ -n "$num" ]] || continue
            label="${num} · ${title}"
            if (( idx == 0 )) && [[ "$deleted" != "1" ]]; then
                label="${label} · $(tr efi_bm_default_tag)"
            fi
            [[ "$deleted" == "1" ]] && label="${label} · $(tr efi_bm_deleted_tag)"
            LEFT_PANE_ARGS+=("$label")
            idx=$((idx + 1))
        done < <("$_UI_LIB_DIR/efi-bootmgr.sh" list 2>/dev/null)
        if (( ${#LEFT_PANE_ARGS[@]} > 0 )); then
            return 0
        fi
    fi
    # Fallback: EFI partition file scan.
    if (( left_pane_init_done )); then
        while IFS=$'\t' read -r title type _rest; do
            [[ -n "$title" ]] || continue
            LEFT_PANE_ARGS+=("$title")
        done < "$tmp/entries.tsv"
    else
        LEFT_PANE_SUMMARY="$(tr efi_no_dev "${efi_dev:-$(tr none_option)}")"
    fi
}

# Self-drawn GTK3 panel (PyGObject); falls back to the terminal UI when
# python3-gi / GTK3 or a display is unavailable.
_gtk_available() {
    [[ -f "$_UI_LIB_DIR/gtk-panel.py" ]] && ui_can_gtk
}

_unit_join() {
    local IFS=$'\x1f'
    printf '%s' "$*"
}

# Shared output parser for the GTK panel.
_parse_selection_output() {
    local out="$1" rc="$2"
    local root esp boot home _lm chosen_mode _la chosen_action _lc chosen_cfg _ls _lh _help _le
    IFS='|' read -r root esp boot home _lm chosen_mode _la chosen_action _lc chosen_cfg _ls _lh _help _le <<< "$out"
    SEL_ROOT="$(_dev_from_desc "$root")" || return 1
    SEL_ESP="$(_dev_from_desc "$esp")" || return 1
    SEL_BOOT="$(_dev_from_desc "$boot")" || return 1
    SEL_HOME="$(_dev_from_desc "$home")" || return 1
    case "$chosen_mode" in
        "$(tr mode_uefi)") SEL_MODE="uefi" ;;
        "$(tr mode_bios)") SEL_MODE="bios" ;;
        *)                 SEL_MODE="auto" ;;
    esac
    if (( rc == 11 )); then
        SEL_ACTION="add"
    else
        case "$chosen_action" in
            "$(tr action_menu)") SEL_ACTION="menu" ;;
            *)                   SEL_ACTION="install" ;;
        esac
    fi
    case "$chosen_cfg" in
        "$(tr cfg_target)") SEL_CFG="target" ;;
        *)                  SEL_CFG="host" ;;
    esac
    _apply_scan_state
    # In UEFI mode both action buttons expect an EFI partition to be selected.
    if [[ -z "$SEL_ESP" ]]; then
        local eff="$SEL_MODE"
        if [[ "$eff" == auto ]]; then
            [[ -d /sys/firmware/efi ]] && eff="uefi" || eff="bios"
        fi
        if [[ "$eff" == uefi ]]; then
            if ! gd_error "$(tr app_name)" "$(tr err_efi_required)"; then
                printf '[boot-repair] ERROR: %s\n' "$(tr err_efi_required)" >&2
            fi
            return 1
        fi
    fi
}

# Build the NUL-delimited config for lib/gtk-panel.py and run it.
_select_gtk() {
    local opts mode action cfg tmp cfgfile out rc=0 key val
    local -a all_opts=() part_defaults=()
    opts="$(_combo_options)"
    mode="$(tr mode_auto)!$(tr mode_uefi)!$(tr mode_bios)"
    action="$(tr action_install)!$(tr action_menu)"
    cfg="$(tr cfg_host)!$(tr cfg_target)"
    tmp="$(mktemp -d /tmp/boot-repair-gtk.XXXXXX)"
    cfgfile="$tmp/config"

    _build_efi_pane "$tmp" "uefi"
    local -a entries_uefi=("${LEFT_PANE_ARGS[@]}")
    local summary="$LEFT_PANE_SUMMARY"
    _build_efi_pane "$tmp" "grub"
    local -a entries_grub=("${LEFT_PANE_ARGS[@]}")

    all_opts=("$(tr none_option)" "${PART_LABELS[@]}")
    part_defaults=("$(tr none_option)" "$(tr none_option)" "$(tr none_option)" "$(tr none_option)")

    _kv() { printf '%s\0%s\0' "$1" "$2" >> "$cfgfile"; }
    : > "$cfgfile"
    _kv lib_dir "$_UI_LIB_DIR"
    _kv title "$(tr form_title)"
    _kv intro "$(tr intro)"
    _kv left_title "$(tr efi_bm_title)"
    _kv left_col "$(tr efi_col_title)"
    _kv left_mode "uefi"
    _kv left_summary "$summary"
    _kv left_entries_uefi "$(printf '%s\n' "${entries_uefi[@]}")"
    _kv left_entries_grub "$(printf '%s\n' "${entries_grub[@]}")"

    _kv part_labels "$(_unit_join "$(tr field_root)" "$(tr field_esp)" "$(tr field_boot)" "$(tr field_home)")"
    _kv part_defaults "$(_unit_join "${part_defaults[@]}")"
    _kv part_opts "$(_unit_join "${all_opts[@]}")"
    _kv inline_mode "$(_inline_label inline_mode)"
    _kv mode_label "$(tr field_mode)"
    _kv mode_opts "$(_unit_join "${mode//!/$'\x1f'}")"
    _kv mode_default "$(tr mode_auto)"
    _kv inline_action "$(_inline_label inline_action)"
    _kv action_label "$(tr field_action)"
    _kv action_opts "$(_unit_join "${action//!/$'\x1f'}")"
    _kv action_default "$(tr action_install)"
    _kv inline_cfg "$(_inline_label inline_cfg)"
    _kv cfg_label "$(tr field_cfg)"
    _kv cfg_opts "$(_unit_join "${cfg//!/$'\x1f'}")"
    _kv cfg_default "$(tr cfg_host)"
    _kv inline_help "$(_inline_label inline_help)"
    _kv btn_scan "$(tr btn_scan)"
    _kv btn_help "$(tr btn_help)"
    _kv btn_efi_entries "$(tr btn_efi_entries)"

    _kv cmd_scan "\"$_UI_LIB_DIR/ui-dialogs.sh\" --scan --ui auto --lang \"$UBR_LANG\""
    _kv cmd_help "\"$_UI_LIB_DIR/ui-dialogs.sh\" --help --ui auto --lang \"$UBR_LANG\""
    _kv cmd_efi "\"$_UI_LIB_DIR/ui-dialogs.sh\" --efi-list {0} {1} {2} {3} --ui auto --lang \"$UBR_LANG\""

    local -a esp_devs=("-") esp_labels=("$(tr efi_pick_reset)")
    local edev edesc _erest
    while IFS=$'\t' read -r edev edesc _erest; do
        [[ -n "$edev" ]] || continue
        esp_devs+=("$edev")
        esp_labels+=("$edesc")
    done < <("$_UI_LIB_DIR/esp-target.sh" list 2>/dev/null)
    _kv esp_devices "$(_unit_join "${esp_devs[@]}")"
    _kv esp_labels "$(_unit_join "${esp_labels[@]}")"
    _kv esp_dev "$(_default_efi_dev)"
    _kv grub_no_cfg "$(tr efi_grub_no_cfg)"
    _kv btn_pick_esp "$(tr btn_pick_esp)"
    _kv efi_pick_title "$(tr efi_pick_title)"
    _kv efi_pick_prompt "$(tr efi_pick_prompt)"
    _kv efi_pick_none "$(tr efi_pick_none)"
    _kv efi_pick_current "$(tr efi_pick_current)"
    _kv efi_grub_detail_title "$(tr efi_grub_detail_title)"
    _kv efi_grub_detail_config "$(tr efi_grub_detail_config)"
    _kv efi_grub_detail_name "$(tr efi_grub_detail_name)"
    _kv efi_grub_detail_linux "$(tr efi_grub_detail_linux)"
    _kv efi_grub_detail_initrd "$(tr efi_grub_detail_initrd)"
    _kv efi_grub_detail_extra "$(tr efi_grub_detail_extra)"
    _kv efi_grub_detail_saved "$(tr efi_grub_detail_saved)"
    _kv efi_grub_detail_failed "$(tr efi_grub_detail_failed)"
    _kv efi_grub_detail_no_cfg "$(tr efi_grub_detail_no_cfg)"
    _kv efi_detail_title "$(tr efi_detail_title)"
    _kv efi_detail_body "$(tr efi_detail_body)"

    _kv tab_uefi "$(tr efi_tab_uefi)"
    _kv tab_grub "$(tr efi_tab_grub)"
    _kv bm_title "$(tr efi_bm_title)"
    _kv bm_up "$(tr efi_bm_up)"
    _kv bm_down "$(tr efi_bm_down)"
    _kv bm_default "$(tr efi_bm_default)"
    _kv bm_delete "$(tr efi_bm_delete)"
    _kv bm_delete_title "$(tr efi_bm_delete_title)"
    _kv bm_delete_prompt "$(tr efi_bm_delete_prompt)"
    _kv bm_deleted_tag "$(tr efi_bm_deleted_tag)"
    _kv bm_timeout "$(tr efi_bm_timeout)"
    _kv bm_hide_menu "$(tr efi_bm_hide_menu)"
    _kv bm_local_nvram_pending "$(tr efi_bm_local_nvram_pending)"
    _kv bm_update_grub "$(tr efi_bm_update_grub)"
    _kv bm_default_tag "$(tr efi_bm_default_tag)"
    _kv bm_only_uefi "$(tr efi_bm_only_uefi)"
    _kv bm_no_selection "$(tr efi_bm_no_selection)"
    _kv bm_ok "$(tr efi_bm_ok)"
    _kv bm_fail "$(tr efi_bm_fail)"
    _kv bm_timeout_title "$(tr efi_bm_timeout_title)"
    _kv bm_timeout_prompt "$(tr efi_bm_timeout_prompt)"
    _kv bm_grub_timeout_title "$(tr efi_grub_timeout_title)"
    _kv bm_grub_timeout_prompt "$(tr efi_grub_timeout_prompt)"
    _kv bm_bad_timeout "$(tr efi_bm_bad_timeout)"
    _kv bm_commit_title "$(tr efi_bm_commit_title)"
    _kv bm_commit_ok "$(tr efi_bm_commit_ok)"
    _kv bm_commit_fail "$(tr efi_bm_commit_fail)"
    _kv bm_disable_esp_title "$(tr efi_bm_disable_esp_title)"
    _kv bm_disable_esp_prompt "$(tr efi_bm_disable_esp_prompt)"
    _kv bm_disable_esp_check "$(tr efi_bm_disable_esp_check)"
    _kv bm_disable_esp_dir "$(tr efi_bm_disable_esp_dir)"
    _kv bm_disable_esp_browse "$(tr efi_bm_disable_esp_browse)"
    _kv bm_disable_esp_need_dir "$(tr efi_bm_disable_esp_need_dir)"
    _kv bm_disable_esp_failed "$(tr efi_bm_disable_esp_failed)"
    _kv grub_entry_tag "$(tr efi_grub_entry_tag)"
    _kv btn_cancel "$(tr btn_cancel)"
    _kv btn_ok "$(tr btn_ok)"
    _kv btn_add "$(tr btn_add)"
    _kv btn_backup "$(tr btn_backup)"
    _kv btn_restore "$(tr btn_restore)"
    _kv btn_rebuild_efi "$(tr btn_rebuild_efi)"
    _kv efi_bm_default_tag "$(tr efi_bm_default_tag)"
    _kv efi_bm_no_selection "$(tr efi_bm_no_selection)"
    _kv efi_rebuild_title "$(tr efi_rebuild_title)"
    _kv efi_rebuild_prompt "$(tr efi_rebuild_prompt)"
    _kv efi_rebuild_source_type "$(tr efi_rebuild_source_type)"
    _kv efi_rebuild_source_iso "$(tr efi_rebuild_source_iso)"
    _kv efi_rebuild_source_efi "$(tr efi_rebuild_source_efi)"
    _kv efi_rebuild_source_path "$(tr efi_rebuild_source_path)"
    _kv efi_rebuild_candidates "$(tr efi_rebuild_candidates)"
    _kv efi_rebuild_browse_iso "$(tr efi_rebuild_browse_iso)"
    _kv efi_rebuild_browse_dir "$(tr efi_rebuild_browse_dir)"
    _kv efi_rebuild_esp_dev "$(tr efi_rebuild_esp_dev)"
    _kv efi_rebuild_label "$(tr efi_rebuild_label)"
    _kv efi_rebuild_root "$(tr efi_rebuild_root)"
    _kv efi_rebuild_opt_nvram "$(tr efi_rebuild_opt_nvram)"
    _kv efi_rebuild_opt_removable "$(tr efi_rebuild_opt_removable)"
    _kv efi_rebuild_need_fields "$(tr efi_rebuild_need_fields)"
    _kv efi_rebuild_ok_title "$(tr efi_rebuild_ok_title)"
    _kv efi_rebuild_fail_title "$(tr efi_rebuild_fail_title)"
    _kv backup_title "$(tr backup_title)"
    _kv backup_default_name "$(tr backup_default_name)"
    _kv backup_ok "$(tr backup_ok)"
    _kv backup_write_failed "$(tr backup_write_failed)"
    _kv backup_restore_title "$(tr backup_restore_title)"
    _kv backup_restore_prompt "$(tr backup_restore_prompt)"
    _kv backup_restore_ok "$(tr backup_restore_ok)"
    _kv backup_restore_failed "$(tr backup_restore_failed)"

    if out="$(python3 "$_UI_LIB_DIR/gtk-panel.py" "$cfgfile" 2>"$tmp/err")"; then
        rc=0
    else
        rc=$?
    fi
    if (( rc != 10 && rc != 11 )); then
        cat "$tmp/err" >&2
        rm -rf "$tmp"
        return 1
    fi
    rm -rf "$tmp"
    _parse_selection_output "$out" "$rc"
}

# Plain terminal fallback (SSH / no GUI).
_cli_pick() {
    local title="$1" required="$2" ans i
    echo "--- $title ---" >&2
    for ((i = 0; i < ${#PART_DEVICES[@]}; i++)); do
        printf '  %2d) %s\n' "$((i + 1))" "${PART_LABELS[$i]}" >&2
    done
    read -r -p "$(tr cli_prompt_num)${required:+$(tr cli_required_mark)}: " ans || true
    if [[ -z "$ans" ]]; then
        if (( required )); then return 1; fi
        printf ''
        return 0
    fi
    if [[ "$ans" =~ ^[0-9]+$ ]]; then
        (( ans >= 1 && ans <= ${#PART_DEVICES[@]} )) || return 1
        printf '%s\n' "${PART_DEVICES[$((ans - 1))]}"
    else
        _dev_from_desc "$ans"
    fi
}

_select_cli() {
    SEL_ROOT="$(_cli_pick "$(tr cli_pick_root)" 1)" || return 1
    SEL_ESP="$(_cli_pick "$(tr cli_pick_esp)" 0)" || return 1
    if [[ -n "$SEL_ESP" ]]; then
        local efi_ans
        read -r -p "$(tr efi_view_prompt) [y/N] " efi_ans || true
        if [[ "$efi_ans" == y || "$efi_ans" == Y || "$efi_ans" == yes || "$efi_ans" == YES ]]; then
            "$_UI_LIB_DIR/ui-dialogs.sh" --efi-list "$SEL_ESP" --ui cli --lang "$UBR_LANG" || true
        fi
    fi
    SEL_BOOT="$(_cli_pick "$(tr cli_pick_boot)" 0)" || return 1
    SEL_HOME="$(_cli_pick "$(tr cli_pick_home)" 0)" || return 1
    local ans
    echo "$(tr intro)" >&2
    read -r -p "$(tr cli_action_prompt): " ans || true
    case "$ans" in
        2) SEL_ACTION="menu" ;;
        3) SEL_ACTION="add" ;;
        *) SEL_ACTION="install" ;;
    esac
    read -r -p "$(tr cli_mode_prompt): " ans || true
    case "$ans" in
        uefi|UEFI) SEL_MODE="uefi" ;;
        bios|BIOS) SEL_MODE="bios" ;;
        *)         SEL_MODE="auto" ;;
    esac
    if [[ "$SEL_ACTION" == "add" ]]; then
        read -r -p "$(tr cli_cfg_prompt): " ans || true
        case "$ans" in
            2) SEL_CFG="target" ;;
            *) SEL_CFG="host" ;;
        esac
    fi
    read -r -p "$(tr cli_scan_prompt) " ans || true
    if [[ "$ans" == y || "$ans" == Y || "$ans" == yes || "$ans" == YES ]]; then
        "$_UI_LIB_DIR/ui-dialogs.sh" --scan --ui cli --lang "$UBR_LANG" || true
        _apply_scan_state
    fi
}

# Main entry: choose UI backend and collect selections.
select_partitions() {
    scan_partitions || return 1
    if [[ -n "${DISPLAY:-}" ]] && _gtk_available; then
        _select_gtk
    else
        _select_cli
    fi || return 1
    [[ -n "$SEL_ROOT" ]] || { echo "$(tr err_root_required)" >&2; return 1; }
    # If the user picked a FAT32 /boot and left ESP empty, treat /boot as ESP.
    if [[ -z "$SEL_ESP" && -n "$SEL_BOOT" ]]; then
        local ft
        ft="$(lsblk -n -o FSTYPE "$SEL_BOOT" 2>/dev/null || true)"
        case "$ft" in vfat|fat*|msdos) SEL_ESP="$SEL_BOOT" ;; esac
    fi
}

# Mount the selected partitions under $1 in dependency order.
# Refuses to touch partitions already mounted elsewhere by the Live system.
mount_target() {
    local target="$1" dev cur
    MOUNTED_LIST=()
    for dev in "$SEL_ROOT" "$SEL_ESP" "$SEL_BOOT" "$SEL_HOME"; do
        [[ -n "$dev" ]] || continue
        [[ -b "$dev" ]] || { echo "$(tr err_not_block): $dev" >&2; return 1; }
        cur="$(findmnt -n -o TARGET "$dev" 2>/dev/null || true)"
        if [[ -n "$cur" ]]; then
            trf err_already_mounted "$dev" "$cur" >&2
            return 1
        fi
    done

    mkdir -p "$target"
    mount "$SEL_ROOT" "$target" || return 1
    MOUNTED_LIST+=("$target")

    if [[ -n "$SEL_BOOT" ]]; then
        mkdir -p "$target/boot"
        mount "$SEL_BOOT" "$target/boot" || return 1
        MOUNTED_LIST+=("$target/boot")
    fi
    if [[ -n "$SEL_ESP" && "$SEL_ESP" != "$SEL_BOOT" ]]; then
        mkdir -p "$target/boot/efi"
        mount "$SEL_ESP" "$target/boot/efi" || return 1
        MOUNTED_LIST+=("$target/boot/efi")
    fi
    if [[ -n "$SEL_HOME" ]]; then
        mkdir -p "$target/home"
        mount "$SEL_HOME" "$target/home" || return 1
        MOUNTED_LIST+=("$target/home")
    fi
}

# Reverse-order unmount, safe to call from an EXIT trap.
umount_target() {
    local i
    for ((i = ${#MOUNTED_LIST[@]} - 1; i >= 0; i--)); do
        umount "${MOUNTED_LIST[$i]}" 2>/dev/null || true
    done
    MOUNTED_LIST=()
}
