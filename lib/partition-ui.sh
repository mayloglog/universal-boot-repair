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
export UBR_SCAN_STATE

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
        # Strip characters that would break yad '!' lists or zenity columns.
        label="${label//[|!]/}"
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

# yad form: mount points + inline descriptions above the red-box items,
# FBTN buttons for the green-box items, and two action buttons at the bottom.
# Supports both yad >= 15 (positional defaults) and older yad (:VALUE syntax).
_select_yad() {
    local opts mode action cfg scan_cmd help_cmd out rc=0 new_syntax=0
    local -a labels=() types=() defaults=() args=()
    opts="$(_combo_options)"
    mode="$(tr mode_auto)!$(tr mode_uefi)!$(tr mode_bios)"
    action="$(tr action_install)!$(tr action_menu)"
    cfg="$(tr cfg_host)!$(tr cfg_target)"
    scan_cmd="\"$_UI_LIB_DIR/ui-dialogs.sh\" --scan --ui yad --lang \"$UBR_LANG\""
    help_cmd="\"$_UI_LIB_DIR/ui-dialogs.sh\" --help --ui yad --lang \"$UBR_LANG\""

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

    _yad_new_syntax && new_syntax=1
    args=(--form --title="$(tr form_title)" --text="$(tr intro)" \
        --width=1000 --separator="|")
    local i
    for ((i = 0; i < ${#labels[@]}; i++)); do
        if (( new_syntax )); then
            args+=("--field=${labels[$i]}:${types[$i]}")
        elif [[ -n "${types[$i]}" ]]; then
            args+=("--field=${labels[$i]}:${types[$i]}:${defaults[$i]}")
        else
            args+=("--field=${labels[$i]}")
        fi
    done
    args+=(--button="$(tr btn_cancel):1" \
           --button="$(tr btn_overwrite):10" \
           --button="$(tr btn_add):11")
    if (( new_syntax )); then args+=("${defaults[@]}"); fi

    if out="$(yad "${args[@]}" 2>/dev/null)"; then rc=0; else rc=$?; fi
    (( rc == 10 || rc == 11 )) || return 1

    local root esp boot home _lm chosen_mode _la chosen_action _lc chosen_cfg _ls _lh _help
    IFS='|' read -r root esp boot home _lm chosen_mode _la chosen_action _lc chosen_cfg _ls _lh _help <<< "$out"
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
    if [[ -n "${DISPLAY:-}" ]] && command -v yad >/dev/null 2>&1; then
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
