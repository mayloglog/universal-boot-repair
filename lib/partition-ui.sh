#!/bin/bash
# Partition discovery, interactive selection (yad / zenity / CLI) and
# mount management for universal-boot-repair.
#
# Outputs (global variables consumed by boot-repair.sh):
#   SEL_ROOT    device for "/"          (required)
#   SEL_ESP     device for "/boot/efi"  (optional, FAT32)
#   SEL_BOOT    device for "/boot"      (optional)
#   SEL_HOME    device for "/home"      (optional)
#   SEL_MODE    auto | uefi | bios
#   SEL_ACTION  install | menu
#   SEL_OSPROBER  0 | 1
#   MOUNTED_LIST   array of mount points created by mount_target(), in order

PART_DEVICES=()
PART_LABELS=()
MOUNTED_LIST=()

SEL_ROOT=""
SEL_ESP=""
SEL_BOOT=""
SEL_HOME=""
SEL_MODE="auto"
SEL_ACTION="install"
SEL_OSPROBER=1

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
    command -v lsblk >/dev/null || { echo "lsblk missing" >&2; return 1; }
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
    (( ${#PART_DEVICES[@]} > 0 )) || { echo "no mountable partitions found" >&2; return 1; }
}

# Map a user-selected description back to its device path.
_dev_from_desc() {
    local desc="$1" i
    [[ -n "$desc" && "$desc" != "无" ]] || return 0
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
    local out="无"
    local item
    for item in "${PART_LABELS[@]}"; do
        out="${out}!${item}"
    done
    printf '%s' "$out"
}

# yad form: all mount points in one dialog.
_select_yad() {
    local opts mode action
    opts="$(_combo_options)"
    mode="自动!UEFI!BIOS/Legacy"
    action="重装 GRUB 引导器并重建菜单!仅重建 GRUB 菜单（补齐引导项）"
    local out
    out="$(yad --form --title="通用启动修复器 · Arch" \
        --text="选择目标系统的分区，然后点击「开始修复」。离线即可工作，无需联网。" \
        --width=760 --separator="|" \
        --field="根分区 /:CB:${opts}" \
        --field="EFI 分区 (FAT32):CB:${opts}" \
        --field="/boot 分区 (可选):CB:${opts}" \
        --field="/home 分区 (可选):CB:${opts}" \
        --field="引导模式:CB:${mode}" \
        --field="操作:CB:${action}" \
        --field="扫描其他系统 (os-prober):CHK:TRUE" \
        --button="取消:1" --button="开始修复:0" 2>/dev/null)" || return 1

    IFS='|' read -r root esp boot home chosen_mode chosen_action prober <<< "$out"
    SEL_ROOT="$(_dev_from_desc "$root")" || return 1
    SEL_ESP="$(_dev_from_desc "$esp")" || return 1
    SEL_BOOT="$(_dev_from_desc "$boot")" || return 1
    SEL_HOME="$(_dev_from_desc "$home")" || return 1
    case "$chosen_mode" in
        UEFI*)         SEL_MODE="uefi" ;;
        BIOS*)         SEL_MODE="bios" ;;
        *)             SEL_MODE="auto" ;;
    esac
    case "$chosen_action" in
        *仅重建*)      SEL_ACTION="menu" ;;
        *)             SEL_ACTION="install" ;;
    esac
    [[ "$prober" == "TRUE" ]] && SEL_OSPROBER=1 || SEL_OSPROBER=0
}

# zenity fallback: one --list prompt per mount point.
_zenity_pick() {
    local title="$1" required="$2" out
    local -a args=()
    if (( ! required )); then
        args+=(FALSE "none" "不挂载")
    fi
    local i
    for ((i = 0; i < ${#PART_DEVICES[@]}; i++)); do
        args+=(FALSE "${PART_DEVICES[$i]}" "${PART_LABELS[$i]}")
    done
    out="$(zenity --list --title="通用启动修复器" --text="$title" \
        --column="设备" --column="分区信息" --hide-column=1 \
        "${args[@]}" 2>/dev/null || true)"
    printf '%s' "$out"
}

_select_zenity() {
    local out
    out="$(_zenity_pick "选择根分区 /（必选）" 1)" || return 1
    SEL_ROOT="$out"
    SEL_ESP="$(_zenity_pick "选择 EFI 分区（FAT32，UEFI 必选；BIOS 可留空）" 0)" || return 1
    SEL_BOOT="$(_zenity_pick "选择独立的 /boot 分区（可选）" 0)" || return 1
    SEL_HOME="$(_zenity_pick "选择独立的 /home 分区（可选）" 0)" || return 1
    out="$(zenity --list --title="通用启动修复器" --text="选择操作" \
        --column="值" --column="操作" --hide-column=1 \
        TRUE "install" "重装 GRUB 引导器并重建菜单" \
        FALSE "menu" "仅重建 GRUB 菜单（补齐引导项）" 2>/dev/null || true)"
    SEL_ACTION="${out:-install}"
    out="$(zenity --list --title="通用启动修复器" --text="选择引导模式" \
        --column="值" --column="模式" --hide-column=1 \
        TRUE "auto" "自动" \
        FALSE "uefi" "UEFI" \
        FALSE "bios" "BIOS/Legacy" 2>/dev/null || true)"
    SEL_MODE="${out:-auto}"
}

# Plain terminal fallback (SSH / no GUI).
_cli_pick() {
    local title="$1" required="$2" ans i
    echo "--- $title ---" >&2
    for ((i = 0; i < ${#PART_DEVICES[@]}; i++)); do
        printf '  %2d) %s\n' "$((i + 1))" "${PART_LABELS[$i]}" >&2
    done
    read -r -p "输入编号或设备路径${required:+（必选）}: " ans || true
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
    SEL_ROOT="$(_cli_pick "选择根分区 /" 1)" || return 1
    SEL_ESP="$(_cli_pick "选择 EFI 分区 (FAT32, UEFI 必选)" 0)" || return 1
    SEL_BOOT="$(_cli_pick "选择 /boot 分区 (可选)" 0)" || return 1
    SEL_HOME="$(_cli_pick "选择 /home 分区 (可选)" 0)" || return 1
    local ans
    read -r -p "操作 [1=重装引导器并重建菜单 / 2=仅重建菜单] (默认 1): " ans || true
    [[ "$ans" == "2" ]] && SEL_ACTION="menu" || SEL_ACTION="install"
    read -r -p "引导模式 [auto/uefi/bios] (默认 auto): " ans || true
    case "$ans" in
        uefi|UEFI) SEL_MODE="uefi" ;;
        bios|BIOS) SEL_MODE="bios" ;;
        *)         SEL_MODE="auto" ;;
    esac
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
    [[ -n "$SEL_ROOT" ]] || { echo "root partition is required" >&2; return 1; }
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
        [[ -b "$dev" ]] || { echo "not a block device: $dev" >&2; return 1; }
        cur="$(findmnt -n -o TARGET "$dev" 2>/dev/null || true)"
        if [[ -n "$cur" ]]; then
            echo "$dev is already mounted at $cur; unmount it before continuing" >&2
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
