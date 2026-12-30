#!/bin/bash
# Backup and restore EFI boot files, UEFI firmware boot entries and GRUB configs.
#
# The backup is a portable .tar.gz archive containing:
#   manifest          key=value metadata (target, ESP device/PARTUUID, config paths)
#   efi-nvram.txt     raw `efibootmgr -v` snapshot (Boot#### + device paths)
#   efi-info.txt      raw `efibootmgr` output (BootOrder + Timeout)
#   efi-files/EFI/    copy of the ESP's EFI/ directory (bootloaders, grub.cfg, ...)
#   grub-files/       GRUB config files stored by their absolute path minus '/'
#                     (e.g. etc/default/grub, boot/grub/grub.cfg)
#
# Restore writes every file back to its original location after saving the
# current version as <file>.ubr-bak, recreates missing Boot#### firmware entries
# with native `efibootmgr -c`, and reapplies BootOrder / Timeout with the native
# `efibootmgr -o` / `-t`. It deliberately does NOT run update-grub, so a
# restored grub.cfg is not overwritten by a menu rebuild.
#
# Usage:
#   backup-restore.sh backup <archive.tar.gz>
#   backup-restore.sh inspect <archive.tar.gz>
#   backup-restore.sh restore <archive.tar.gz>
#
# Set UBR_ESP_DEV=<esp block device> to back up / restore another disk's ESP.
# When absent, the ESP is selected by manifest PARTUUID (restore) or by the
# currently mounted /boot/efi / first FAT candidate (backup).

set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$_LIB_DIR/i18n.sh"
# shellcheck disable=SC1091
source "$_LIB_DIR/esp-target.sh"

trap esp_cleanup EXIT

UBR_ESP_DEV="${UBR_ESP_DEV:-}"
WORK=""

fail() { printf '%s\n' "$*" >&2; exit 1; }

_manifest_get() {
    local file="$1" key="$2"
    sed -n "s/^${key}=//p" "$file" | head -1 || true
}

_lsblk_field_of() {
    local dev="$1" key="$2" line
    line="$(lsblk -P -o "$key" "$dev" 2>/dev/null | head -1 || true)"
    _lsblk_field "$line" "$key"
}

_esp_dev_pick() {
    local i line mnt
    if [[ -n "$UBR_ESP_DEV" && -b "$UBR_ESP_DEV" ]]; then
        printf '%s' "$UBR_ESP_DEV"
        return 0
    fi
    esp_list_candidates
    for ((i = 0; i < ${#ESP_CANDIDATES[@]}; i++)); do
        line="$(lsblk -P -o MOUNTPOINT "${ESP_CANDIDATES[$i]}" 2>/dev/null | head -1 || true)"
        mnt="$(_lsblk_field "$line" MOUNTPOINT)"
        if [[ "$mnt" == "/boot/efi" ]]; then
            printf '%s' "${ESP_CANDIDATES[$i]}"
            return 0
        fi
    done
    if (( ${#ESP_CANDIDATES[@]} > 0 )); then
        printf '%s' "${ESP_CANDIDATES[0]}"
    fi
}

_disk_part_of_partuuid() {
    local pu="$1" line name pkname num disk pdev
    line="$(lsblk -P -o NAME,PKNAME,PARTUUID 2>/dev/null | grep -F "PARTUUID=\"$pu\"" | head -1 || true)"
    name="$(_lsblk_field "$line" NAME)"
    pkname="$(_lsblk_field "$line" PKNAME)"
    [[ -n "$name" && -n "$pkname" ]] || return 1
    disk="/dev/$pkname"
    [[ -b "$disk" ]] || disk="$pkname"
    pdev="/dev/$name"
    [[ -b "$pdev" ]] || pdev="$name"
    num="$(cat "/sys/block/$pkname/$name/partition" 2>/dev/null || true)"
    [[ -n "$num" ]] || return 1
    printf '%s %s %s' "$disk" "$num" "$pdev"
}

_esp_dev_restore() {
    local manifest="$1" pu dev pdev
    if [[ -n "$UBR_ESP_DEV" && -b "$UBR_ESP_DEV" ]]; then
        printf '%s' "$UBR_ESP_DEV"
        return 0
    fi
    pu="$(_manifest_get "$manifest" ESP_PARTUUID)"
    if [[ -n "$pu" ]]; then
        read -r _ _ pdev < <(_disk_part_of_partuuid "$pu") || true
        if [[ -n "${pdev:-}" && -b "$pdev" ]]; then
            printf '%s' "$pdev"
            return 0
        fi
    fi
    dev="$(_manifest_get "$manifest" ESP_DEV)"
    [[ -n "$dev" && -b "$dev" ]] && printf '%s' "$dev"
}

_save_grub_file() {
    local src="$1" base="$2" rel
    [[ -n "$src" && -f "$src" ]] || return 0
    if [[ -n "$base" && "$base" != "/" && "$src" == "$base/"* ]]; then
        rel="${src#"$base/"}"
    else
        rel="${src#/}"
    fi
    [[ -n "$rel" ]] || return 0
    mkdir -p "$WORK/grub-files/$(dirname "$rel")"
    cp -p "$src" "$WORK/grub-files/$rel"
}

cmd_backup() {
    local out="${1:-}" dev="" target="host" base="/" pu="" uuid=""
    local grub_cfg="" grub_defaults="" grub_env="" cand
    [[ -n "$out" ]] || fail "$(tr backup_no_path)"
    mkdir -p "$(dirname "$out")" || fail "$(trf backup_write_failed "$out")"
    [[ "$out" == /* ]] || out="$PWD/$out"

    WORK="$(mktemp -d /tmp/boot-repair-backup.XXXXXX)"
    mkdir -p "$WORK/efi-files" "$WORK/grub-files"
    : > "$WORK/efi-nvram.txt"
    : > "$WORK/efi-info.txt"

    dev="$(_esp_dev_pick || true)"
    if [[ -n "$dev" ]]; then
        pu="$(_lsblk_field_of "$dev" PARTUUID)"
        uuid="$(_lsblk_field_of "$dev" UUID)"
        # Copy ESP EFI/ files (read-only mount; existing mount points reused).
        if _mount_dev "$dev" ro; then
            ESP_DIR="$_mounted_dir"
            if [[ -d "$ESP_DIR/EFI" ]]; then
                cp -a "$ESP_DIR/EFI" "$WORK/efi-files/" || true
            fi
        fi
        # Resolve the real grub.cfg (following ESP stub configfile if needed).
        if esp_resolve_grub "$dev" ro; then
            grub_cfg="$GRUB_CFG"
            grub_defaults="$GRUB_DEFAULTS"
            grub_env="$GRUB_ENV"
            if [[ -n "$ROOT_DIR" && "$ROOT_DIR" != "/" ]]; then
                target="external"
                base="$ROOT_DIR"
            else
                base="/"
            fi
        fi
    fi
    if [[ -z "$grub_cfg" ]]; then
        for cand in /boot/grub2/grub.cfg /boot/grub/grub.cfg \
                    /boot/efi/EFI/ubuntu/grub.cfg /boot/efi/EFI/debian/grub.cfg \
                    /boot/efi/EFI/fedora/grub.cfg /boot/efi/EFI/arch/grub.cfg \
                    /boot/efi/EFI/Manjaro/grub.cfg; do
            [[ -f "$cand" ]] && { grub_cfg="$cand"; break; }
        done
        [[ -f /etc/default/grub ]] && grub_defaults="/etc/default/grub"
        [[ -f /boot/grub/grubenv ]] && grub_env="/boot/grub/grubenv"
        [[ -f /boot/grub2/grubenv ]] && grub_env="/boot/grub2/grubenv"
    fi
    _save_grub_file "$grub_cfg" "$base"
    _save_grub_file "$grub_defaults" "$base"
    _save_grub_file "$grub_env" "$base"
    if [[ -n "$base" && "$base" != "/" && -f "$base/etc/boot-repair-grub.state" ]]; then
        _save_grub_file "$base/etc/boot-repair-grub.state" "$base"
    elif [[ -f /etc/boot-repair-grub.state ]]; then
        _save_grub_file /etc/boot-repair-grub.state /
    fi

    if [[ -d /sys/firmware/efi ]] && command -v efibootmgr >/dev/null 2>&1; then
        efibootmgr -v > "$WORK/efi-nvram.txt" 2>/dev/null || true
        efibootmgr > "$WORK/efi-info.txt" 2>/dev/null || true
    fi

    {
        printf 'UBR_BACKUP=1\n'
        printf 'VERSION=1\n'
        printf 'CREATED=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
        printf 'TARGET=%s\n' "$target"
        printf 'ESP_DEV=%s\n' "$dev"
        printf 'ESP_PARTUUID=%s\n' "$pu"
        printf 'ESP_UUID=%s\n' "$uuid"
        printf 'GRUB_CFG_REL=%s\n' "${grub_cfg#/}"
        printf 'GRUB_DEFAULTS_REL=%s\n' "${grub_defaults#/}"
    } > "$WORK/manifest"

    tar --exclude='*.ubr-bak' -czf "$out" -C "$WORK" \
        manifest efi-nvram.txt efi-info.txt efi-files grub-files || \
        fail "$(trf backup_write_failed "$out")"
    printf '%s\n' "$(trf backup_ok "$out")"
}

cmd_inspect() {
    local path="${1:-}" created target dev pu n_efi n_grub order timeout
    [[ -n "$path" && -f "$path" ]] || fail "$(tr backup_no_file)"
    WORK="$(mktemp -d /tmp/boot-repair-inspect.XXXXXX)"
    tar -xzf "$path" -C "$WORK" manifest efi-nvram.txt efi-info.txt 2>/dev/null || \
        fail "$(tr backup_bad_file)"
    [[ "$(_manifest_get "$WORK/manifest" UBR_BACKUP)" == "1" ]] || \
        fail "$(tr backup_bad_file)"
    created="$(_manifest_get "$WORK/manifest" CREATED)"
    target="$(_manifest_get "$WORK/manifest" TARGET)"
    dev="$(_manifest_get "$WORK/manifest" ESP_DEV)"
    pu="$(_manifest_get "$WORK/manifest" ESP_PARTUUID)"
    order="$(sed -n 's/^BootOrder:[[:space:]]*//p' "$WORK/efi-info.txt" | head -1 || true)"
    timeout="$(sed -n 's/^Timeout:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$WORK/efi-info.txt" | head -1 || true)"
    n_efi="$(grep -c '^Boot[0-9A-Fa-f]\{4\}' "$WORK/efi-nvram.txt" 2>/dev/null || true)"
    n_grub="$(tar -tzf "$path" 2>/dev/null | grep -c '^grub-files/.*[^/]$' || true)"
    printf '%s\n' "$(trf backup_inspect_created "$created")"
    printf '%s\n' "$(trf backup_inspect_target "$target" "$dev" "$pu")"
    printf '%s\n' "$(trf backup_inspect_counts "$n_efi" "$n_grub")"
    printf '%s\n' "$(trf backup_inspect_order "${order:--}" "${timeout:--}")"
}

_restore_nvram() {
    local current line num title rest path hd_inner pu efi_path disk partnum
    local order timeout item n cur_order
    local -a valid=() want=() final=()
    [[ -d /sys/firmware/efi ]] && command -v efibootmgr >/dev/null 2>&1 || {
        printf '%s\n' "$(tr backup_no_efi)"
        return 0
    }
    current="$(efibootmgr -v 2>/dev/null || true)"
    while IFS= read -r line; do
        [[ "$line" =~ ^(Boot[0-9A-Fa-f]{4})\*?[[:space:]]+(.*)$ ]] || continue
        num="${BASH_REMATCH[1]}"
        rest="${BASH_REMATCH[2]}"
        title="${rest%%$'\t'*}"
        title="${title%"${title##*[![:space:]]}"}"
        path="${rest#*$'\t'}"
        if grep -qE "^${num}\*?[[:space:]]" <<< "$current"; then continue; fi
        if [[ "$path" == HD\(*\)* ]]; then
            hd_inner="${path#HD(}"
            hd_inner="${hd_inner%%)*}"
            efi_path="${path#*)/}"
            IFS=',' read -r _ _ pu _ <<< "$hd_inner"
            read -r disk partnum _ < <(_disk_part_of_partuuid "$pu") || true
            if [[ -n "${disk:-}" && -n "${partnum:-}" && "$efi_path" != "$path" ]]; then
                efi_path="${efi_path//\\//}"
                [[ "$efi_path" == /* ]] || efi_path="/$efi_path"
                if efibootmgr -c -b "${num#Boot}" -d "$disk" -p "$partnum" \
                        -L "$title" -l "$efi_path" >/dev/null 2>&1; then
                    printf '%s\n' "$(trf backup_nvram_created "$num")"
                else
                    printf '%s\n' "$(trf backup_nvram_failed "$num")"
                fi
            else
                printf '%s\n' "$(trf backup_nvram_skipped "$num")"
            fi
        else
            printf '%s\n' "$(trf backup_nvram_skipped "$num")"
        fi
    done < "$WORK/efi-nvram.txt"

    order="$(sed -n 's/^BootOrder:[[:space:]]*//p' "$WORK/efi-info.txt" | head -1 | command tr -d ' ' || true)"
    timeout="$(sed -n 's/^Timeout:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$WORK/efi-info.txt" | head -1 || true)"
    if [[ -n "$order" ]]; then
        cur_order="$(efibootmgr -v 2>/dev/null | sed -n 's/^BootOrder:[[:space:]]*//p' | head -1 | command tr -d ' ' || true)"
        IFS=',' read -r -a valid <<< "$cur_order"
        IFS=',' read -r -a want <<< "$order"
        for n in "${want[@]}"; do
            n="${n#Boot}"
            [[ -n "$n" ]] || continue
            for item in "${valid[@]}"; do
                if [[ "$item" == "$n" ]]; then final+=("$n"); break; fi
            done
        done
        if (( ${#final[@]} > 0 )); then
            if efibootmgr -o "$(IFS=,; printf '%s' "${final[*]}")" >/dev/null 2>&1; then
                printf '%s\n' "$(trf backup_nvram_order "$(IFS=,; printf '%s' "${final[*]}")")"
            fi
        fi
    fi
    if [[ "$timeout" =~ ^[0-9]+$ ]] && (( timeout <= 65535 )); then
        if efibootmgr -t "$timeout" >/dev/null 2>&1; then
            printf '%s\n' "$(trf backup_nvram_timeout "$timeout")"
        fi
    fi
    return 0
}

cmd_restore() {
    local path="${1:-}" manifest dev="" target base="/" f rel dest out="" efi_count=0
    [[ -n "$path" && -f "$path" ]] || fail "$(tr backup_no_file)"
    WORK="$(mktemp -d /tmp/boot-repair-restore.XXXXXX)"
    tar -xzf "$path" -C "$WORK" 2>/dev/null || fail "$(tr backup_bad_file)"
    manifest="$WORK/manifest"
    [[ "$(_manifest_get "$manifest" UBR_BACKUP)" == "1" ]] || fail "$(tr backup_bad_file)"

    dev="$(_esp_dev_restore "$manifest")"
    target="$(_manifest_get "$manifest" TARGET)"
    if [[ -n "$dev" ]] && esp_resolve_grub "$dev" rw; then
        if [[ -n "$ROOT_DIR" && "$ROOT_DIR" != "/" ]]; then
            base="$ROOT_DIR"
        else
            base="/"
        fi
    elif [[ -n "$dev" ]] && _mount_dev "$dev" rw; then
        ESP_DIR="$_mounted_dir"
        base="/"
        [[ "$target" == "external" ]] && base="$ESP_DIR"
    else
        base="/"
    fi

    if [[ -d "$WORK/grub-files" ]]; then
        while IFS= read -r -d '' f; do
            rel="${f#"$WORK/grub-files/"}"
            if [[ "$base" == "/" ]]; then
                dest="/$rel"
            else
                dest="$base/$rel"
            fi
            mkdir -p "$(dirname "$dest")" || continue
            [[ -f "$dest" ]] && cp -p "$dest" "$dest.ubr-bak" 2>/dev/null || true
            if cp -p "$f" "$dest" 2>/dev/null; then
                out+="$(trf backup_restored_file "$dest")"$'\n'
            else
                out+="$(trf backup_restore_failed "$dest")"$'\n'
            fi
        done < <(find "$WORK/grub-files" -type f -print0 2>/dev/null)
    fi

    if [[ -d "$WORK/efi-files/EFI" && -n "$ESP_DIR" && -w "$ESP_DIR" ]]; then
        while IFS= read -r -d '' f; do
            rel="${f#"$WORK/efi-files/"}"
            dest="$ESP_DIR/$rel"
            mkdir -p "$(dirname "$dest")" || continue
            if [[ -f "$dest" ]] && ! cmp -s "$f" "$dest"; then
                cp -p "$dest" "$dest.ubr-bak" 2>/dev/null || true
            fi
            if cp -p "$f" "$dest" 2>/dev/null; then
                efi_count=$((efi_count + 1))
            else
                out+="$(trf backup_restore_failed "$dest")"$'\n'
            fi
        done < <(find "$WORK/efi-files/EFI" -type f -print0 2>/dev/null)
        if (( efi_count > 0 )); then
            out+="$(trf backup_restored_efi_count "$efi_count")"$'\n'
        fi
    fi

    out+="$(_restore_nvram)"$'\n'
    sync
    printf '%s\n' "$(trf backup_restore_ok "$out")"
}

case "${1:-}" in
    backup)  cmd_backup "${2:-}" ;;
    inspect) cmd_inspect "${2:-}" ;;
    restore) cmd_restore "${2:-}" ;;
    *)       exit 1 ;;
esac
