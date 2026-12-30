#!/bin/bash
# Partition discovery, localized interactive selection (yad / zenity / CLI)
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
        # Strip characters that would break yad '!' lists, zenity columns or
        # the FBTN command line.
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

_combo_options() {
    local out="$(tr none_option)" item
    for item in "${PART_LABELS[@]}"; do
        out="${out}!${item}"
    done
    printf '%s' "$out"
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

# Detect yad --field syntax. New yad (7.x / 15.x) uses
#   --field=LABEL[!TOOLTIP][:TYPE]  with initial values as positional args,
# while old 0.x uses --field=LABEL:TYPE:VALUE.
# Prefer capability markers from help/man; fall back to major version.
_yad_new_syntax() {
    local text v major
    text="$(yad --help-form 2>/dev/null; yad --help-all 2>/dev/null)"
    if grep -q 'LABEL\[!TOOLTIP\]' <<< "$text"; then return 0; fi
    if command -v man >/dev/null 2>&1; then
        text="$(man yad 2>/dev/null | col -b 2>/dev/null || true)"
        if grep -q 'LABEL\[!TOOLTIP\]\[:TYPE\]' <<< "$text"; then return 0; fi
        if grep -q 'LABEL\[:TYPE\]\[:VALUE\]' <<< "$text"; then return 1; fi
    fi
    v="$(yad --version 2>/dev/null | sed -n 's/^[^0-9]*\([0-9][0-9]*\).*/\1/p' | head -1)"
    major="${v:-0}"
    (( major >= 7 ))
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

# Interactive EFI partition picker for the yad paned fallback.
_efi_pick_esp() {
    local out dev edev edesc _erest rc=0
    local -a args=("$(tr efi_pick_reset)" "")
    while IFS=$'\t' read -r edev edesc _erest; do
        [[ -n "$edev" ]] || continue
        args+=("$edev" "$edesc")
    done < <("$_UI_LIB_DIR/esp-target.sh" list 2>/dev/null)
    if command -v yad >/dev/null 2>&1; then
        out="$(yad --list --title="$(tr efi_pick_title)" \
            --text="$(tr efi_pick_prompt)" \
            --column="DEV" --column="$(tr efi_col_title)" \
            --hide-column=1 --print-column=1 --width=540 --height=320 \
            --button="$(tr btn_cancel):1" --button="$(tr btn_ok):0" \
            "${args[@]}" 2>/dev/null)" || rc=$?
    elif command -v zenity >/dev/null 2>&1; then
        out="$(zenity --list --title="$(tr efi_pick_title)" \
            --text="$(tr efi_pick_prompt)" \
            --column="DEV" --column="$(tr efi_col_title)" \
            --hide-column=1 "${args[@]}" 2>/dev/null)" || rc=$?
    else
        return 0
    fi
    (( rc == 0 )) || return 0
    dev="$(printf '%s' "$out" | head -1)"
    [[ -b "$dev" ]] || dev=""
    printf '%s' "$dev" > "$UBR_ESP_STATE"
}

# Localized message box for the BOOTICE-style boot manager actions.
_ui_message() {
    local title="$1" text="$2"
    if command -v yad >/dev/null 2>&1; then
        yad --info --title="$title" --text="$text" --width=560 \
            --button="$(tr btn_close):0" 2>/dev/null || true
    elif command -v zenity >/dev/null 2>&1; then
        zenity --info --title="$title" --text="$text" --width=560 2>/dev/null || true
    else
        printf '%s\n%s\n' "$title" "$text"
    fi
}

# Run one native boot-manager / GRUB action and report its outcome.
# $1 = script name (efi-bootmgr.sh | grub-menu.sh), $2 = action label, rest = args.
_bm_run() {
    local script="$1" label="$2" rc=0 result target
    target="$(_efi_target_dev)"
    result="$(UBR_ESP_DEV="$target" "$_UI_LIB_DIR/$script" "${@:3}" 2>&1)" || rc=$?
    if (( rc == 0 )); then
        _ui_message "$(tr efi_bm_title)" "$(trf efi_bm_ok "$label" "$result")"
    else
        _ui_message "$(tr efi_bm_title)" "$(trf efi_bm_fail "$label" "$result")"
    fi
}

# Drop staged EFI / GRUB changes (Cancel) so staged deletions are restored.
_bm_discard() {
    "$_UI_LIB_DIR/efi-bootmgr.sh" discard >/dev/null 2>&1 || true
    UBR_ESP_DEV="$(_efi_target_dev)" "$_UI_LIB_DIR/grub-menu.sh" discard >/dev/null 2>&1 || true
}

# Stage deletion of one selected boot entry after an explicit confirmation.
_bm_delete() {
    local script="$1" sel="$2" rc=0
    if command -v yad >/dev/null 2>&1; then
        yad --question --title="$(tr efi_bm_delete_title)" \
            --text="$(trf efi_bm_delete_prompt "$sel")" \
            --width=520 --button="$(tr btn_cancel):1" --button="$(tr btn_ok):0" 2>/dev/null || rc=$?
    elif command -v zenity >/dev/null 2>&1; then
        zenity --question --title="$(tr efi_bm_delete_title)" \
            --text="$(trf efi_bm_delete_prompt "$sel")" --width=520 2>/dev/null || rc=$?
    else
        return 1
    fi
    (( rc == 0 )) || return 0
    _bm_run "$script" "$(tr efi_bm_delete)" stage-delete "$sel"
}

# Backup / restore dialogs for the yad paned fallback.
_backup_dialog() {
    local path="" rc=0 out
    if command -v yad >/dev/null 2>&1; then
        path="$(yad --file --save --title="$(tr backup_title)" \
            --filename="$HOME/$(tr backup_default_name)" \
            --button="$(tr btn_cancel):1" --button="$(tr btn_ok):0" 2>/dev/null)" || rc=$?
    elif command -v zenity >/dev/null 2>&1; then
        path="$(zenity --file-selection --save --confirm-overwrite \
            --title="$(tr backup_title)" \
            --filename="$HOME/$(tr backup_default_name)" 2>/dev/null)" || rc=$?
    else
        return 0
    fi
    (( rc == 0 && -n "$path" )) || return 0
    out="$(UBR_ESP_DEV="$(_efi_target_dev)" \
        "$_UI_LIB_DIR/backup-restore.sh" backup "$path" 2>&1)" || true
    _ui_message "$(tr backup_title)" "$out"
}

_restore_dialog() {
    local path="" rc=0 info confirm=0 out
    if command -v yad >/dev/null 2>&1; then
        path="$(yad --file --open --title="$(tr backup_restore_title)" \
            --file-filter='*.tar.gz *.tgz *.tar' \
            --button="$(tr btn_cancel):1" --button="$(tr btn_ok):0" 2>/dev/null)" || rc=$?
    elif command -v zenity >/dev/null 2>&1; then
        path="$(zenity --file-selection --title="$(tr backup_restore_title)" \
            --file-filter='*.tar.gz *.tgz *.tar' 2>/dev/null)" || rc=$?
    else
        return 0
    fi
    (( rc == 0 && -n "$path" )) || return 0
    info="$(UBR_ESP_DEV="$(_efi_target_dev)" \
        "$_UI_LIB_DIR/backup-restore.sh" inspect "$path" 2>&1)" || {
        _ui_message "$(tr backup_restore_title)" "$info"
        return 0
    }
    if command -v yad >/dev/null 2>&1; then
        yad --question --title="$(tr backup_restore_title)" \
            --text="$(trf backup_restore_prompt "$info")" \
            --width=560 --button="$(tr btn_cancel):1" --button="$(tr btn_ok):0" 2>/dev/null || confirm=$?
    elif command -v zenity >/dev/null 2>&1; then
        zenity --question --title="$(tr backup_restore_title)" \
            --text="$(trf backup_restore_prompt "$info")" --width=560 2>/dev/null || confirm=$?
    else
        return 0
    fi
    (( confirm == 0 )) || return 0
    out="$(UBR_ESP_DEV="$(_efi_target_dev)" \
        "$_UI_LIB_DIR/backup-restore.sh" restore "$path" 2>&1)" || true
    _ui_message "$(tr backup_restore_title)" "$out"
}

# Commit staged EFI settings, rebuild the host GRUB menu and apply staged
# GRUB order / default / timeout (native commands only).
_efi_commit() {
    local rc=0 result grub_result="" summary target
    target="$(_efi_target_dev)"
    # While editing another disk's ESP in GRUB view, never commit staged local
    # NVRAM changes left over from the UEFI view.
    result=""
    if [[ "$LEFT_MODE" == "uefi" || -z "$target" ]]; then
        result="$("$_UI_LIB_DIR/efi-bootmgr.sh" commit 2>&1)" || rc=$?
        if (( rc != 0 )); then
            _ui_message "$(tr efi_bm_commit_title)" "$(trf efi_bm_commit_fail "$result")"
            return 0
        fi
    fi
    grub_result="$(UBR_ESP_DEV="$target" "$_UI_LIB_DIR/grub-menu.sh" commit 2>&1)" || rc=$?
    if (( rc != 0 )); then
        _ui_message "$(tr efi_bm_commit_title)" "$(trf efi_bm_commit_fail "$grub_result")"
        return 0
    fi
    summary="$result"
    if [[ -n "$grub_result" ]]; then
        summary+=$'\n'"$grub_result"
    fi
    _ui_message "$(tr efi_bm_commit_title)" "$(trf efi_bm_commit_ok "$summary")"
}

_efi_bm_timeout() {
    local cur="" ans="" rc=0 title prompt script
    if [[ "$LEFT_MODE" == "uefi" ]]; then
        cur="$(efibootmgr 2>/dev/null | sed -n 's/^Timeout:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -1)"
        cur="${cur:-0}"
        title="$(tr efi_bm_timeout_title)"
        prompt="$(trf efi_bm_timeout_prompt "$cur")"
        script="efi-bootmgr.sh"
    else
        cur="$(UBR_ESP_DEV="$(_efi_target_dev)" "$_UI_LIB_DIR/grub-menu.sh" current-timeout 2>/dev/null || true)"
        [[ "$cur" =~ ^[0-9]+$ ]] || cur=0
        title="$(tr efi_grub_timeout_title)"
        prompt="$(trf efi_grub_timeout_prompt "$cur")"
        script="grub-menu.sh"
    fi
    if command -v yad >/dev/null 2>&1; then
        ans="$(yad --entry --title="$title" \
            --text="$prompt" \
            --entry-text="$cur" --width=460 \
            --button="$(tr btn_cancel):1" --button="$(tr btn_ok):0" 2>/dev/null)" || rc=$?
    elif command -v zenity >/dev/null 2>&1; then
        ans="$(zenity --entry --title="$title" \
            --text="$prompt" \
            --entry-text="$cur" --width=460 2>/dev/null)" || rc=$?
    else
        printf '%s\n' "$prompt"
        read -r ans || rc=1
    fi
    (( rc == 0 )) || return 0
    [[ "$ans" =~ ^[0-9]+$ ]] && (( ans <= 65535 )) || {
        _ui_message "$(tr efi_bm_title)" "$(trf efi_bm_bad_timeout "$ans")"
        return 0
    }
    _bm_run "$script" "$(tr efi_bm_timeout)" stage-timeout "$ans"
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
    efi_dev="$(_efi_target_dev)"
    if [[ -z "$efi_dev" ]]; then
        for ((i = 0; i < ${#PART_DEVICES[@]}; i++)); do
            ft="$(lsblk -n -o FSTYPE "${PART_DEVICES[$i]}" 2>/dev/null || true)"
            case "$ft" in
                vfat|fat*|msdos)
                    if [[ "${PART_LABELS[$i]}" == *"(mounted: /boot/efi)"* || "${PART_LABELS[$i]}" == *"[ESP"* ]]; then
                        efi_dev="${PART_DEVICES[$i]}"
                        break
                    fi
                    [[ -n "$efi_dev" ]] || efi_dev="${PART_DEVICES[$i]}" ;;
            esac
        done
    fi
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

# Self-drawn GTK3 panel (PyGObject) is preferred when available: unlike yad
# --plug it lets us place the UEFI/GRUB switch in the red-box header of the
# left pane. Falls back to the yad paned form on hosts without python3-gi.
_gtk_available() {
    [[ -f "$_UI_LIB_DIR/gtk-panel.py" ]] && command -v python3 >/dev/null 2>&1 && \
        python3 -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk' >/dev/null 2>&1
}

_unit_join() {
    local IFS=$'\x1f'
    printf '%s' "$*"
}

# Shared output parser for the GTK panel and the yad form.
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
            yad --error --title="$(tr app_name)" --text="$(tr err_efi_required)" 2>/dev/null || true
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
    _kv grub_entry_tag "$(tr efi_grub_entry_tag)"
    _kv btn_cancel "$(tr btn_cancel)"
    _kv btn_ok "$(tr btn_ok)"
    _kv btn_add "$(tr btn_add)"
    _kv btn_backup "$(tr btn_backup)"
    _kv btn_restore "$(tr btn_restore)"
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

# yad form: mount points + inline descriptions above the red-box items,
# FBTN buttons for the green-box items, and two action buttons at the bottom.
# When yad supports --paned/--plug, the EFI boot entry list is docked in a
# permanent left pane (BOOTICE-style), with intro text moved to the right pane
# and BOOTICE-style boot order / default / timeout / update-grub actions.
# Supports both yad >= 15 (positional defaults) and older yad (:VALUE syntax).
_select_yad() {
    local opts mode action cfg scan_cmd help_cmd efi_cmd out rc=0 new_syntax=0
    local use_paned=0 key tmp="" left_pid="" right_pid="" help_text last_out=""
    local sel_boot="" left_sel="" intro_text="" uefi_btn grub_btn pane_title
    local -a labels=() types=() defaults=() args=() form_args=() btn_args=()
    opts="$(_combo_options)"
    mode="$(tr mode_auto)!$(tr mode_uefi)!$(tr mode_bios)"
    action="$(tr action_install)!$(tr action_menu)"
    cfg="$(tr cfg_host)!$(tr cfg_target)"
    scan_cmd="\"$_UI_LIB_DIR/ui-dialogs.sh\" --scan --ui auto --lang \"$UBR_LANG\""
    help_cmd="\"$_UI_LIB_DIR/ui-dialogs.sh\" --help --ui auto --lang \"$UBR_LANG\""
    # Pass the first four fields as candidates; ui-dialogs.sh picks the FAT32
    # ESP. The button is placed last so %1..%4 can only ever refer to the four
    # partition combo boxes, regardless of whether yad numbers %N from 0 or 1.
    efi_cmd="\"$_UI_LIB_DIR/ui-dialogs.sh\" --efi-list '%1' '%2' '%3' '%4' --ui auto --lang \"$UBR_LANG\""

    # Field order is fixed; output values arrive in this same order.
    _add_field() { labels+=("$1"); types+=("$2"); defaults+=("$3"); }
    _add_field "$(tr field_root)"     "CB"  "$opts"
    _add_field "$(tr field_esp)"      "CB"  "$opts"
    _add_field "$(tr field_boot)"     "CB"  "$opts"
    _add_field "$(tr field_home)"     "CB"  "$opts"
    _add_field "$(_inline_label inline_mode)"   "LBL" " "
    _add_field "$(tr field_mode)"     "CB"  "$mode"
    _add_field "$(_inline_label inline_action)" "LBL" " "
    _add_field "$(tr field_action)"   "CB"  "$action"
    _add_field "$(_inline_label inline_cfg)"    "LBL" " "
    _add_field "$(tr field_cfg)"      "CB"  "$cfg"
    _add_field "$(tr btn_scan)"       "FBTN" "$scan_cmd"
    _add_field "$(_inline_label inline_help)"   "LBL" " "
    _add_field "$(tr btn_help)"       "FBTN" "$help_cmd"
    _add_field "$(tr btn_efi_entries)" "FBTN" "$efi_cmd"

    _yad_new_syntax && new_syntax=1
    form_args=(--form --separator="|")
    local i
    for ((i = 0; i < ${#labels[@]}; i++)); do
        if (( new_syntax )); then
            form_args+=("--field=${labels[$i]}:${types[$i]}")
        elif [[ -n "${types[$i]}" ]]; then
            form_args+=("--field=${labels[$i]}:${types[$i]}:${defaults[$i]}")
        else
            form_args+=("--field=${labels[$i]}")
        fi
    done
    if (( new_syntax )); then form_args+=("${defaults[@]}"); fi

    help_text="$(yad --help-all 2>/dev/null)"
    if grep -q -- '--paned' <<< "$help_text" && grep -q -- '--plug=' <<< "$help_text"; then
        use_paned=1
    fi

    if (( ! use_paned )); then
        btn_args=(--button="$(tr btn_cancel):1" \
                  --button="$(tr btn_add):11")
    fi

    while true; do
        if (( use_paned )); then
            uefi_btn="$(tr efi_tab_uefi)"
            grub_btn="$(tr efi_tab_grub)"
            [[ "$LEFT_MODE" == "uefi" ]] && uefi_btn="$(trf efi_tab_active "$uefi_btn")"
            [[ "$LEFT_MODE" == "grub" ]] && grub_btn="$(trf efi_tab_active "$grub_btn")"
            # Left group: UEFI/GRUB switch + compact firmware/GRUB actions.
            # Right group: cancel / overwrite / add, separated by --buttons-layout=edge.
            btn_args=(--button="$uefi_btn:30" \
                      --button="$grub_btn:31" \
                      --button="$(tr efi_bm_up):20" \
                      --button="$(tr efi_bm_down):21" \
                      --button="$(tr efi_bm_default):22" \
                      --button="$(tr efi_bm_delete):27" \
                      --button="$(tr efi_bm_timeout):23" \
                      --button="$(tr efi_bm_update_grub):24" \
                      --button="$(tr btn_pick_esp):25" \
                      --button="$(tr efi_bm_edit):26" \
                      --button="$(tr btn_backup):28" \
                      --button="$(tr btn_restore):29" \
                      --button="$(tr btn_cancel):1" \
                      --button="$(tr btn_add):11")
            # Restore the right-hand form selections after a toolbar action or
            # a UEFI/GRUB view switch, so the user never loses their input.
            if [[ -n "$last_out" ]]; then
                local -a saved=()
                IFS='|' read -r -a saved <<< "$last_out"
                if (( ${#saved[@]} == ${#defaults[@]} )); then
                    for ((i = 0; i < ${#defaults[@]}; i++)); do
                        [[ "${types[$i]}" == "CB" && -n "${saved[$i]}" ]] && \
                            defaults[$i]="${saved[$i]}"
                    done
                fi
            fi
            # Rebuild form_args with possibly updated combo defaults.
            form_args=(--form --separator="|")
            for ((i = 0; i < ${#labels[@]}; i++)); do
                if (( new_syntax )); then
                    form_args+=("--field=${labels[$i]}:${types[$i]}")
                elif [[ -n "${types[$i]}" ]]; then
                    form_args+=("--field=${labels[$i]}:${types[$i]}:${defaults[$i]}")
                else
                    form_args+=("--field=${labels[$i]}")
                fi
            done
            if (( new_syntax )); then form_args+=("${defaults[@]}"); fi

            tmp="$(mktemp -d /tmp/boot-repair-ui.XXXXXX)"
            key="$$"
            _build_efi_pane "$tmp" "$LEFT_MODE"
            intro_text="$(tr intro)"
            [[ -z "$LEFT_PANE_SUMMARY" ]] || \
                intro_text="${intro_text}"$'\n'"${LEFT_PANE_SUMMARY}"
            if [[ "$LEFT_MODE" == "grub" ]]; then
                pane_title="$(tr efi_grub_title)"
            else
                pane_title="$(tr efi_bm_title)"
            fi
            local -a left_args=(--plug="$key" --tabnum=1 --list \
                --column="$(tr efi_col_title)" \
                --text="$pane_title" --width=380 --no-buttons)
            left_args+=("${LEFT_PANE_ARGS[@]}")
            local -a right_args=(--plug="$key" --tabnum=2 --text="$intro_text" \
                "${form_args[@]}")
            local -a pane_args=(--paned --key="$key" --orient=hor --splitter=380 \
                --title="$(tr form_title)" --buttons-layout=edge \
                --width=1220 --height=720 "${btn_args[@]}")
            yad "${left_args[@]}" >"$tmp/left.out" 2>/dev/null &
            left_pid=$!
            yad "${right_args[@]}" >"$tmp/right.out" 2>/dev/null &
            right_pid=$!
            if yad "${pane_args[@]}"; then rc=0; else rc=$?; fi
            wait "$left_pid" 2>/dev/null || true
            wait "$right_pid" 2>/dev/null || true
            left_sel="$(<"$tmp/left.out")"
            out="$(<"$tmp/right.out")"
            rm -rf "$tmp"
            [[ -z "$out" ]] || last_out="$out"
            sel_boot="$(grep -oE 'Boot[0-9A-Fa-f]{4}' <<< "$left_sel" | head -1 || true)"
            local tag def_tag sel_grub sel_id script
            tag="$(tr efi_grub_entry_tag)"
            def_tag="$(tr efi_bm_default_tag)"
            sel_grub="${left_sel#"${tag} · "}"
            sel_grub="${sel_grub% · ${def_tag}}"
            case "$rc" in
                30) LEFT_MODE="uefi"; continue ;;
                31) LEFT_MODE="grub"; continue ;;
                20|21|22|23|27)
                    if [[ "$LEFT_MODE" == "uefi" ]]; then
                        sel_id="$sel_boot"; script="efi-bootmgr.sh"
                    else
                        sel_id="$sel_grub"; script="grub-menu.sh"
                    fi
                    if (( rc != 23 )) && [[ -z "$sel_id" ]]; then
                        _ui_message "$(tr efi_bm_title)" "$(tr efi_bm_no_selection)"
                        continue
                    fi
                    case "$rc" in
                        20) _bm_run "$script" "$(tr efi_bm_up)" stage-move "$sel_id" -1 ;;
                        21) _bm_run "$script" "$(tr efi_bm_down)" stage-move "$sel_id" 1 ;;
                        22) _bm_run "$script" "$(tr efi_bm_default)" stage-default "$sel_id" ;;
                        23) _efi_bm_timeout ;;
                        27) _bm_delete "$script" "$sel_id" ;;
                    esac
                    continue ;;
                24) _efi_commit; continue ;;
                28) _backup_dialog; continue ;;
                29) _restore_dialog; continue ;;
                25)
                    _efi_pick_esp
                    local picked
                    picked="$(_efi_target_dev)"
                    if [[ -n "$picked" ]]; then
                        local j
                        for ((j = 0; j < ${#PART_LABELS[@]}; j++)); do
                            if [[ "${PART_LABELS[$j]}" == "$picked  "* ]]; then
                                defaults[1]="${PART_LABELS[$j]}"
                                break
                            fi
                        done
                    else
                        defaults[1]="$(tr none_option)"
                    fi
                    continue ;;
                26)
                    if [[ "$LEFT_MODE" == "grub" ]]; then
                        tag="$(tr efi_grub_entry_tag)"
                        def_tag="$(tr efi_bm_default_tag)"
                        sel_grub="${left_sel#"${tag} · "}"
                        sel_grub="${sel_grub% · ${def_tag}}"
                        [[ -n "$sel_grub" ]] || \
                            _ui_message "$(tr efi_bm_title)" "$(tr efi_bm_no_selection)"
                        UBR_ESP_DEV="$(_efi_target_dev)" \
                            "$_UI_LIB_DIR/esp-entry-edit.sh" "$sel_grub" \
                            --ui yad --lang "$UBR_LANG" 2>/dev/null || true
                    else
                        sel_boot="$(grep -oE 'Boot[0-9A-Fa-f]{4}' <<< "$left_sel" | head -1 || true)"
                        if [[ -n "$sel_boot" ]]; then
                            line="$(efibootmgr -v 2>/dev/null | grep -E "^${sel_boot}\\*?[[:space:]]" | head -1 || true)"
                            _ui_message "$(tr efi_detail_title)" "$(trf efi_detail_body \
                                "$sel_boot" "${line#* }" "-" "${line#*$'\t'}")"
                        else
                            _ui_message "$(tr efi_bm_title)" "$(tr efi_bm_no_selection)"
                        fi
                    fi
                    continue ;;
                11) break ;;
                1) _bm_discard; return 1 ;;
                *) return 1 ;;
            esac
        else
            args=(--form --title="$(tr form_title)" --text="$(tr intro)" \
                --width=1000 --separator="|" "${form_args[@]}" "${btn_args[@]}")
            if out="$(yad "${args[@]}" 2>/dev/null)"; then rc=0; else rc=$?; fi
            break
        fi
    done

    (( rc == 11 )) || return 1
    [[ -n "$out" ]] || return 1
    _parse_selection_output "$out" "$rc"
}

# zenity fallback: one --list prompt per mount point.
_zenity_pick() {
    local title="$1" required="$2" out
    local -a args=()
    if (( ! required )); then
        args+=(FALSE "none" "$(tr none_option)")
    fi
    local i
    for ((i = 0; i < ${#PART_DEVICES[@]}; i++)); do
        args+=(FALSE "${PART_DEVICES[$i]}" "${PART_LABELS[$i]}")
    done
    out="$(zenity --list --title="$(tr app_name)" --text="$title" \
        --column="Device" --column="Partition" --hide-column=1 \
        "${args[@]}" 2>/dev/null || true)"
    printf '%s' "$out"
}

_select_zenity() {
    local out
    out="$(_zenity_pick "$(tr cli_pick_root)" 1)" || return 1
    SEL_ROOT="$out"
    SEL_ESP="$(_zenity_pick "$(tr cli_pick_esp)" 0)" || return 1
    if [[ -n "$SEL_ESP" ]] && \
       zenity --question --title="$(tr app_name)" --text="$(tr efi_view_prompt)" 2>/dev/null; then
        "$_UI_LIB_DIR/ui-dialogs.sh" --efi-list "$SEL_ESP" --ui zenity --lang "$UBR_LANG" || true
    fi
    SEL_BOOT="$(_zenity_pick "$(tr cli_pick_boot)" 0)" || return 1
    SEL_HOME="$(_zenity_pick "$(tr cli_pick_home)" 0)" || return 1
    out="$(zenity --list --title="$(tr app_name)" --text="$(tr field_action)" \
        --column="Value" --column="Action" --hide-column=1 \
        TRUE "install" "$(tr action_install)" \
        FALSE "menu" "$(tr action_menu)" \
        FALSE "add" "$(tr action_add)" 2>/dev/null || true)"
    SEL_ACTION="${out:-install}"
    out="$(zenity --list --title="$(tr app_name)" --text="$(tr field_mode)" \
        --column="Value" --column="Mode" --hide-column=1 \
        TRUE "auto" "$(tr mode_auto)" \
        FALSE "uefi" "$(tr mode_uefi)" \
        FALSE "bios" "$(tr mode_bios)" 2>/dev/null || true)"
    SEL_MODE="${out:-auto}"
    if [[ "$SEL_ACTION" == "add" ]]; then
        out="$(zenity --list --title="$(tr app_name)" --text="$(tr field_cfg)" \
            --column="Value" --column="Target" --hide-column=1 \
            TRUE "host" "$(tr cfg_host)" \
            FALSE "target" "$(tr cfg_target)" 2>/dev/null || true)"
        SEL_CFG="${out:-host}"
    fi
    if zenity --question --title="$(tr app_name)" --text="$(tr cli_scan_prompt)" 2>/dev/null; then
        "$_UI_LIB_DIR/ui-dialogs.sh" --scan --ui zenity --lang "$UBR_LANG" || true
        _apply_scan_state
    fi
    zenity --info --title="$(tr help_title)" --text="$(tr warning_disk_tool)" 2>/dev/null || true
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
    elif [[ -n "${DISPLAY:-}" ]] && command -v yad >/dev/null 2>&1; then
        _select_yad
    elif [[ -n "${DISPLAY:-}" ]] && command -v zenity >/dev/null 2>&1; then
        _select_zenity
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
