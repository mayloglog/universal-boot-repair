#!/bin/bash
# Thin shell wrapper around lib/gtk-dialogs.py (the single GTK3 dialog backend).
# All helper dialogs go through these functions; when no GUI is available they
# return non-zero so callers use their plain-text CLI path.

_GTK_DIALOGS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_GTK_DIALOGS="$_GTK_DIALOGS_DIR/gtk-dialogs.py"

ui_can_gtk() {
    [[ -n "${DISPLAY:-}" && -f "$_GTK_DIALOGS" ]] && command -v python3 >/dev/null 2>&1 && \
        python3 -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk' >/dev/null 2>&1
}

# gd_info TITLE TEXT [WIDTH] [HEIGHT] [CLOSE_LABEL]
gd_info() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" info --title "$1" --text "$2" \
        --width "${3:-600}" --height "${4:-400}" --close "${5:-}" </dev/null
}

# gd_error TITLE TEXT
gd_error() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" error --title "$1" --text "$2" </dev/null
}

# gd_confirm TITLE TEXT [YES_LABEL] [NO_LABEL] -> 0 yes, 1 no
gd_confirm() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" confirm --title "$1" --text "$2" \
        --yes "${3:-}" --no "${4:-}" </dev/null
}

# gd_entry TITLE TEXT DEFAULT [YES_LABEL] [NO_LABEL] -> stdout=value
gd_entry() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" entry --title "$1" --text "$2" --default "$3" \
        --yes "${4:-}" --no "${5:-}" </dev/null
}

# gd_file TITLE save|open DEFAULT FILTER [YES_LABEL] [NO_LABEL] -> stdout=path
gd_file() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" file --title "$1" --mode "$2" --default "$3" \
        --filter "${4:-}" --yes "${5:-}" --no "${6:-}" </dev/null
}

# gd_list TITLE TEXT "COL1|COL2|..." -> stdin: value<TAB>col1..., stdout: value
gd_list() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" list --title "$1" --text "$2" --cols "$3" \
        --width "${4:-620}" --height "${5:-420}"
}

# gd_efi_browser TITLE TEXT "C1|C2|C3|C4" "L1|...|L9" PROPS BACK CLOSE
# stdin: 10 TAB-separated fields per entry
gd_efi_browser() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" efi-browser --title "$1" --text "$2" --cols "$3" \
        --labels "$4" --props "$5" --back "$6" --close "$7"
}

# gd_entry_edit TITLE TEXT "L1|L2|L3|L4" [YES] [NO]
# stdin: 4 lines, stdout: 4 lines
gd_entry_edit() {
    ui_can_gtk || return 2
    python3 "$_GTK_DIALOGS" entry-edit --title "$1" --text "$2" --labels "$3" \
        --yes "${4:-}" --no "${5:-}"
}
