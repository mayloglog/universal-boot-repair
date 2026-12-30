#!/bin/bash
# Helper dialogs invoked by yad form buttons:
#   --scan      Scan other OS with os-prober
#   --help      Detailed options and warnings
#   --efi-list  Read-only BOOTICE-style browser of boot entries on an EFI partition
# Usage:
#   ui-dialogs.sh --scan|--help  --ui yad|zenity|cli
#   ui-dialogs.sh --efi-list DEV_OR_DESC --ui yad|zenity|cli
set -euo pipefail
LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_ORIG_ARGS=("$@")
for ((_i = 0; _i < ${#_ORIG_ARGS[@]}; _i++)); do
    if [[ "${_ORIG_ARGS[$_i]}" == "--lang" && -n "${_ORIG_ARGS[$((_i + 1))]:-}" ]]; then
        export BOOT_REPAIR_LANG="${_ORIG_ARGS[$((_i + 1))]}"
    fi
done
# shellcheck source=i18n.sh
source "$LIB_DIR/i18n.sh"

ACTION=""
UI="auto"
EFI_CANDIDATES=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --scan) ACTION="scan"; shift ;;
        --help) ACTION="help"; shift ;;
        --efi-list)
            ACTION="efi-list"
            shift
            # Collect following positional candidates until the next option.
            while [[ $# -gt 0 && "$1" != --* ]]; do
                EFI_CANDIDATES+=("$1")
                shift
            done
            ;;
        --ui)   UI="${2:-auto}"; shift 2 ;;
        --lang) shift 2 ;;
        *)      exit 1 ;;
    esac
done

# Resolve the actual dialog backend. A caller (e.g. the GTK panel) may pass
# --ui yad even on hosts where yad is not installed; fall back to zenity,
# python3-gi (Gtk3), or plain text instead of silently doing nothing.
pick_ui() {
    local want="$1"
    if [[ -n "${DISPLAY:-}" ]]; then
        if [[ "$want" == "yad" ]] && command -v yad >/dev/null 2>&1; then echo yad; return; fi
        if [[ "$want" == "zenity" ]] && command -v zenity >/dev/null 2>&1; then echo zenity; return; fi
        if command -v yad >/dev/null 2>&1; then echo yad; return; fi
        if command -v zenity >/dev/null 2>&1; then echo zenity; return; fi
        if command -v python3 >/dev/null 2>&1 && \
           python3 -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk' >/dev/null 2>&1
        then
            echo gtk; return
        fi
    fi
    echo cli
}
UI="$(pick_ui "$UI")"

STATE_FILE="${UBR_SCAN_STATE:-/tmp/boot-repair-scan-${UID}.state}"

gtk_text_dialog() {
    local title="$1" text="$2" close_label="$3"
    python3 - "$title" "$text" "$close_label" <<'PY'
import sys
try:
    import gi
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gtk
except Exception as exc:
    print(f"[ui-dialogs] GTK dialog unavailable: {exc}", file=sys.stderr)
    sys.exit(1)
title, text, close_label = sys.argv[1], sys.argv[2], sys.argv[3]
win = Gtk.Window(title=title)
win.set_default_size(760, 480)
win.set_border_width(8)
box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
sw = Gtk.ScrolledWindow()
sw.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)
tv = Gtk.TextView()
tv.set_editable(False)
tv.set_cursor_visible(False)
tv.set_wrap_mode(Gtk.WrapMode.WORD)
tv.get_buffer().set_text(text)
sw.add(tv)
box.pack_start(sw, True, True, 0)
btn = Gtk.Button(label=close_label or "Close")
btn.connect("clicked", lambda _b: win.destroy())
box.pack_start(btn, False, False, 0)
win.add(box)
win.connect("destroy", Gtk.main_quit)
win.show_all()
Gtk.main()
PY
}

show_text() {
    local title="$1" text="$2" file
    case "$UI" in
        gtk)    gtk_text_dialog "$title" "$text" "$(tr btn_close)"; return ;;
        yad|zenity)
                file="$(mktemp)"
                printf '%s\n' "$text" > "$file"
                if [[ "$UI" == "yad" ]]; then
                    yad --text-info --title="$title" --filename="$file" \
                        --width=760 --height=480 --button="$(tr btn_cancel):0" 2>/dev/null || true
                else
                    zenity --text-info --title="$title" --filename="$file" \
                        --width=760 --height=480 2>/dev/null || true
                fi
                rm -f "$file"
                return ;;
    esac
    printf '%s\n' "$text"
}

show_message() {
    local title="$1" text="$2"
    case "$UI" in
        gtk)    gtk_text_dialog "$title" "$text" "$(tr btn_close)" ;;
        yad)    yad --info --title="$title" --text="$text" --width=560 2>/dev/null || true ;;
        zenity) zenity --info --title="$title" --text="$text" --width=560 2>/dev/null || true ;;
        *)      printf '%s\n' "$text" ;;
    esac
}

if [[ "$ACTION" == "help" ]]; then
    show_text "$(tr help_title)" "$(tr help_lines)"$'\n\n'"$(tr warning_disk_tool)"
    exit 0
fi

if [[ "$ACTION" == "scan" ]]; then
    if ! command -v os-prober >/dev/null 2>&1; then
        printf '0\n' > "$STATE_FILE"
        show_message "$(tr scan_title)" "$(tr scan_no_prober)"
        exit 0
    fi
    local_out="$(os-prober 2>/dev/null || true)"
    count="$(printf '%s\n' "$local_out" | grep -c ':' || true)"
    printf '%s\n' "$count" > "$STATE_FILE"
    if (( count > 0 )); then
        show_text "$(tr scan_popup_title)" "$(tr scan_found)"$'\n'"$local_out"
    else
        show_message "$(tr scan_title)" "$(tr scan_no_os)"
    fi
    exit 0
fi

# ---------- read-only EFI boot entry browser (BOOTICE-style) ----------
if [[ "$ACTION" == "efi-list" ]]; then
    # shellcheck source=partition-ui.sh
    source "$LIB_DIR/partition-ui.sh"
    scan_partitions >/dev/null 2>&1 || true
    efi_dev=""
    for cand in "${EFI_CANDIDATES[@]}"; do
        [[ -n "$cand" && "$cand" != "$(tr none_option)" ]] || continue
        resolved="$(_dev_from_desc "$cand" 2>/dev/null || true)"
        [[ -n "$resolved" ]] || resolved="$cand"
        [[ -b "$resolved" || -d "$resolved" ]] || continue
        if [[ -d "$resolved" ]]; then
            efi_dev="$resolved"
            break
        fi
        ft="$(lsblk -n -o FSTYPE "$resolved" 2>/dev/null || true)"
        case "$ft" in
            vfat|fat*|msdos) efi_dev="$resolved"; break ;;
        esac
    done
    if [[ -z "$efi_dev" ]]; then
        show_message "$(tr efi_title)" "$(trf efi_no_dev "${EFI_CANDIDATES[*]:-(none)}")"
        exit 0
    fi

    efi_tmp="$(mktemp -d /tmp/boot-repair-efi-view.XXXXXX)"
    cleanup_efi_view() { rm -rf "$efi_tmp"; }
    trap cleanup_efi_view EXIT

    if ! "$LIB_DIR/efi-scan.sh" "$efi_dev" "$efi_tmp/entries.tsv" "$efi_tmp/part.txt"; then
        show_message "$(tr efi_title)" "$(trf efi_scan_failed "$efi_dev")"
        exit 1
    fi

    declare -A PI=()
    while IFS='=' read -r k v; do
        [[ -n "$k" ]] && PI["$k"]="$v"
    done < "$efi_tmp/part.txt"

    TITLES=(); TYPES=(); FILES=(); MENUS=(); PATHS=(); GUIDS=(); NOTES=()
    while IFS=$'\t' read -r title type efifile menutitle syspath guid note; do
        [[ -n "$title" ]] || continue
        TITLES+=("$title"); TYPES+=("$type"); FILES+=("$efifile")
        MENUS+=("$menutitle"); PATHS+=("$syspath"); GUIDS+=("$guid"); NOTES+=("$note")
    done < "$efi_tmp/entries.tsv"

    part_summary="$(trf efi_part_summary \
        "${PI[DEV]:-?}" "${PI[SIZE]:-?}" "${PI[FSTYPE]:-?}" \
        "${PI[UUID]:-?}" "${PI[DISK_INFO]:-?}")"

    # Plain-text / zenity / yad share the same field layout.
    props_text() {
        local i="$1"
        printf '%s: %s\n' "$(tr efi_prop_device)" "${PI[DISK_INFO]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_partition)" "${PI[PART_INFO]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_devfile)" "${PI[DEV]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_guid)" "${GUIDS[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_title)" "${TITLES[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_file)" "${FILES[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_path)" "${PATHS[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_type)" "${TYPES[$i]:-?}"
        printf '%s: %s\n' "$(tr efi_prop_note)" "${NOTES[$i]:-?}"
    }

    if (( ${#TITLES[@]} == 0 )); then
        show_message "$(tr efi_title)" "$(trf efi_no_entries "$part_summary")"
        exit 0
    fi

    if [[ "$UI" == "cli" || "$UI" == "gtk" ]]; then
        details="$part_summary"
        for ((i = 0; i < ${#TITLES[@]}; i++)); do
            details+=$'\n\n'"[ $((i + 1)) ] ${TITLES[$i]}"$'\n'"$(props_text "$i")"
        done
        if [[ "$UI" == "gtk" ]]; then
            show_text "$(tr efi_title)" "$details"
        else
            printf '%s\n' "$details"
        fi
        exit 0
    fi

    if [[ "$UI" == "zenity" ]]; then
        zargs=()
        for ((i = 0; i < ${#TITLES[@]}; i++)); do
            zargs+=(FALSE "${TITLES[$i]}" "${TYPES[$i]}" "${FILES[$i]}" "${PI[PART_INFO]:-?}")
        done
        chosen="$(zenity --list --title="$(tr efi_title)" --text="$part_summary" \
            --column="$(tr efi_col_title)" --column="$(tr efi_col_type)" \
            --column="$(tr efi_col_file)" --column="$(tr efi_col_part)" \
            --width=940 --height=440 "${zargs[@]}" 2>/dev/null || true)"
        [[ -n "$chosen" ]] || exit 0
        for ((i = 0; i < ${#TITLES[@]}; i++)); do
            if [[ "${TITLES[$i]}" == "$chosen" ]]; then
                show_text "$(tr efi_prop_window)" "$(props_text "$i")"
                break
            fi
        done
        exit 0
    fi

    # yad: BOOTICE-style layout - boot entries on the left, properties on the right.
    list_args=(); prop_labels=(); prop_defaults=(); prop_args=()
    list_args=(--list --title="$(tr efi_title)" --text="$part_summary" \
        --column="$(tr efi_col_title)" --column="$(tr efi_col_type)" \
        --column="$(tr efi_col_file)" --column="$(tr efi_col_part)" \
        --width=980 --height=440 --separator=$'\t')
    for ((i = 0; i < ${#TITLES[@]}; i++)); do
        list_args+=("${TITLES[$i]}" "${TYPES[$i]}" "${FILES[$i]}" "${PI[PART_INFO]:-?}")
    done
    list_args+=(--button="$(tr efi_btn_props):2" --button="$(tr btn_close):0")

    _prop_add() { prop_labels+=("$1"); prop_defaults+=("$2"); }
    _prop_add "$(tr efi_prop_device)"    "${PI[DISK_INFO]:-?}"
    _prop_add "$(tr efi_prop_partition)" "${PI[PART_INFO]:-?}"
    _prop_add "$(tr efi_prop_devfile)"   "${PI[DEV]:-?}"
    _prop_add "$(tr efi_prop_guid)"      "${GUIDS[0]:-?}"
    _prop_add "$(tr efi_prop_title)"     "${TITLES[0]:-?}"
    _prop_add "$(tr efi_prop_file)"      "${FILES[0]:-?}"
    _prop_add "$(tr efi_prop_path)"      "${PATHS[0]:-?}"
    _prop_add "$(tr efi_prop_type)"      "${TYPES[0]:-?}"
    _prop_add "$(tr efi_prop_note)"      "${NOTES[0]:-?}"

    build_prop_args() {
        local idx="$1" i
        prop_defaults[3]="${GUIDS[$idx]:-?}"
        prop_defaults[4]="${TITLES[$idx]:-?}"
        prop_defaults[5]="${FILES[$idx]:-?}"
        prop_defaults[6]="${PATHS[$idx]:-?}"
        prop_defaults[7]="${TYPES[$idx]:-?}"
        prop_defaults[8]="${NOTES[$idx]:-?}"
        prop_args=(--form --title="$(tr efi_prop_window)" \
            --text="$part_summary" --width=680 --separator='|')
        for ((i = 0; i < ${#prop_labels[@]}; i++)); do
            if _yad_new_syntax; then
                prop_args+=("--field=${prop_labels[$i]}:LBL")
            else
                prop_args+=("--field=${prop_labels[$i]}:LBL:${prop_defaults[$i]}")
            fi
        done
        prop_args+=(--button="$(tr efi_btn_back):3" --button="$(tr btn_close):0")
        if _yad_new_syntax; then prop_args+=("${prop_defaults[@]}"); fi
    }

    rc=0
    out="$(yad "${list_args[@]}" 2>/dev/null)" || rc=$?
    while (( rc == 2 )); do
        sel_title="$(printf '%s' "$out" | cut -f1)"
        sel_idx=0
        for ((i = 0; i < ${#TITLES[@]}; i++)); do
            if [[ "${TITLES[$i]}" == "$sel_title" ]]; then sel_idx="$i"; break; fi
        done
        build_prop_args "$sel_idx"
        rc2=0
        yad "${prop_args[@]}" >/dev/null 2>&1 || rc2=$?
        if (( rc2 == 3 )); then
            rc=0
            out="$(yad "${list_args[@]}" 2>/dev/null)" || rc=$?
        else
            break
        fi
    done
    exit 0
fi

exit 1
