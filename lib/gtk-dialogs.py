#!/usr/bin/env python3
"""Unified GTK3 auxiliary dialog backend for universal-boot-repair.

Replaces all yad / zenity helper dialogs so the GUI depends only on
PyGObject + GTK3 (plus a plain CLI fallback when no DISPLAY is present).

Protocol (text parameters on argv, structured rows on stdin):
  gtk-dialogs.py info|error    --title T --text T [--width W --height H]
  gtk-dialogs.py confirm       --title T --text T [--yes L --no L]
  gtk-dialogs.py entry         --title T --text T --default D [--yes L --no L]
  gtk-dialogs.py file          --title T --mode save|open --default D
                               [--filter "*.tar.gz *.tgz"] [--yes L --no L]
  gtk-dialogs.py list          --title T --text T --cols "A|B|..." [--width W --height H]
                               stdin: value<TAB>col1<TAB>col2...
                               stdout: selected value
  gtk-dialogs.py efi-browser   --title T --text T --cols "A|B|C|D"
                               --labels "L1|...|L9" --props L --back L --close L
                               stdin: title<TAB>type<TAB>file<TAB>part<TAB>
                                      device<TAB>partition<TAB>devfile<TAB>
                                      guid<TAB>path<TAB>note
  gtk-dialogs.py entry-edit    --title T --text T --labels "L1|L2|L3|L4"
                               [--yes L --no L]
                               stdin: 4 lines (title, linux, initrd, extra)
                               stdout: US-separated fields (newlines in extra escaped as \\n)

Exit codes: 0 = accepted/closed, 1 = cancelled, 2 = GTK unavailable/bad args.
"""

import argparse
import os
import sys

try:
    import gi
    gi.require_version("Gdk", "3.0")
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gdk, Gtk, Pango
except Exception as exc:
    print(f"[gtk-dialogs] GTK3 unavailable: {exc}", file=sys.stderr)
    sys.exit(2)

STATE = {"code": 0, "out": ""}


def make_window(title, width=600, height=400):
    win = Gtk.Window(title=title)
    win.set_default_size(width, height)
    win.set_position(Gtk.WindowPosition.CENTER)
    win.set_border_width(10)
    win.connect("destroy", lambda _w: Gtk.main_quit())
    return win


def scrolled_text(text, editable=False, wrap=True):
    sw = Gtk.ScrolledWindow()
    sw.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)
    tv = Gtk.TextView()
    tv.set_editable(editable)
    tv.set_cursor_visible(editable)
    if wrap:
        tv.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
    else:
        tv.set_wrap_mode(Gtk.WrapMode.NONE)
    tv.get_buffer().set_text(text or "")
    sw.add(tv)
    return sw, tv


def button_box(buttons):
    box = Gtk.ButtonBox(orientation=Gtk.Orientation.HORIZONTAL)
    box.set_layout(Gtk.ButtonBoxStyle.END)
    box.set_spacing(8)
    for label, callback in buttons:
        btn = Gtk.Button(label=label)
        btn.connect("clicked", callback)
        box.pack_start(btn, False, False, 0)
    return box


def cancel(_btn=None):
    STATE["code"] = 1
    Gtk.main_quit()


def accept(value=""):
    STATE["code"] = 0
    STATE["out"] = value
    Gtk.main_quit()


def show_message(args, is_error=False):
    win = make_window(args.title, args.width, args.height)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
    if is_error:
        hdr = Gtk.Label(label=args.title)
        hdr.set_line_wrap(True)
        hdr.modify_fg(Gtk.StateType.NORMAL, Gdk.Color(red=65535, green=0, blue=0))
        box.pack_start(hdr, False, False, 0)
    sw, _tv = scrolled_text(args.text)
    box.pack_start(sw, True, True, 0)
    box.pack_start(button_box([(args.close or "Close", lambda _b: accept())]),
                   False, False, 0)
    win.add(box)
    win.show_all()
    Gtk.main()
    return STATE["code"]


def show_confirm(args):
    win = make_window(args.title, 560, 220)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
    lbl = Gtk.Label(label=args.text)
    lbl.set_line_wrap(True)
    lbl.set_selectable(True)
    lbl.set_halign(Gtk.Align.START)
    box.pack_start(lbl, True, True, 0)
    box.pack_start(button_box([
        (args.no or "No", lambda _b: cancel()),
        (args.yes or "Yes", lambda _b: accept()),
    ]), False, False, 0)
    win.add(box)
    win.show_all()
    Gtk.main()
    return STATE["code"]


def show_entry(args):
    win = make_window(args.title, 480, 180)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
    lbl = Gtk.Label(label=args.text)
    lbl.set_line_wrap(True)
    lbl.set_halign(Gtk.Align.START)
    box.pack_start(lbl, False, False, 0)
    ent = Gtk.Entry()
    ent.set_text(args.default or "")
    ent.connect("activate", lambda _e: accept(ent.get_text()))
    box.pack_start(ent, False, False, 0)
    box.pack_start(button_box([
        (args.no or "Cancel", lambda _b: cancel()),
        (args.yes or "OK", lambda _b: accept(ent.get_text())),
    ]), False, False, 0)
    win.add(box)
    win.show_all()
    ent.grab_focus()
    Gtk.main()
    if STATE["code"] == 0:
        print(STATE["out"])
    return STATE["code"]


def show_file(args):
    action = Gtk.FileChooserAction.SAVE if args.mode == "save" else Gtk.FileChooserAction.OPEN
    title = args.title or ("Save" if args.mode == "save" else "Open")
    dialog = Gtk.FileChooserDialog(title=title, action=action)
    dialog.add_button(args.no or "Cancel", Gtk.ResponseType.CANCEL)
    dialog.add_button(args.yes or "OK", Gtk.ResponseType.ACCEPT)
    dialog.set_default_size(720, 480)
    if args.default:
        if args.mode == "save":
            dialog.set_current_name(os.path.basename(args.default))
            parent = os.path.dirname(args.default)
            if parent and os.path.isdir(parent):
                dialog.set_current_folder(parent)
        elif os.path.isfile(args.default):
            dialog.set_filename(args.default)
    if args.mode == "save":
        dialog.set_do_overwrite_confirmation(True)
    if args.filter:
        flt = Gtk.FileFilter()
        flt.set_name(args.filter)
        for pattern in args.filter.split():
            flt.add_pattern(pattern)
        dialog.add_filter(flt)
    resp = dialog.run()
    path = dialog.get_filename() if resp == Gtk.ResponseType.ACCEPT else ""
    dialog.destroy()
    if resp == Gtk.ResponseType.ACCEPT and path:
        print(path)
        return 0
    return 1


def show_list(args):
    cols = (args.cols or "Value").split("|")
    model = Gtk.ListStore(str, *[str] * len(cols))
    for line in sys.stdin.read().splitlines():
        if not line:
            continue
        fields = line.split("\t")
        if len(fields) < len(cols) + 1:
            fields += [""] * (len(cols) + 1 - len(fields))
        model.append(fields[: len(cols) + 1])

    win = make_window(args.title, args.width, args.height)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
    if args.text:
        lbl = Gtk.Label(label=args.text)
        lbl.set_line_wrap(True)
        lbl.set_halign(Gtk.Align.START)
        box.pack_start(lbl, False, False, 0)
    sw = Gtk.ScrolledWindow()
    tv = Gtk.TreeView(model=model)
    for i, name in enumerate(cols):
        renderer = Gtk.CellRendererText()
        renderer.set_property("ellipsize", Pango.EllipsizeMode.END)
        column = Gtk.TreeViewColumn(name, renderer, text=i + 1)
        column.set_resizable(True)
        column.set_min_width(80)
        tv.append_column(column)
    sw.add(tv)
    box.pack_start(sw, True, True, 0)
    box.pack_start(button_box([
        (args.no or "Cancel", lambda _b: cancel()),
        (args.yes or "OK", lambda _b: select_row(tv, model)),
    ]), False, False, 0)
    win.add(box)
    tv.connect("row-activated", lambda _v, _p, _c: select_row(tv, model))
    win.show_all()
    Gtk.main()
    if STATE["code"] == 0:
        print(STATE["out"])
    return STATE["code"]


def select_row(treeview, model):
    sel = treeview.get_selection().get_selected()
    it = sel[1]
    if it is None:
        return
    accept(model.get_value(it, 0))


def show_efi_browser(args):
    """BOOTICE-style read-only browser: entry list on the left, properties on the right."""
    rows = []
    for line in sys.stdin.read().splitlines():
        if not line:
            continue
        fields = line.split("\t")
        fields += [""] * (10 - len(fields))
        rows.append(fields[:10])
    if not rows:
        return 0

    cols = (args.cols or "Title|Type|File|Partition").split("|")
    labels = (args.labels or "").split("|")
    # props_text() order: device, partition, devfile, guid, title, file, path, type, note
    prop_idx = [4, 5, 6, 7, 0, 2, 8, 1, 9]

    model = Gtk.ListStore(int, *[str] * len(cols))
    for i, row in enumerate(rows):
        model.append([i] + [row[j] if j < len(row) else "" for j in range(len(cols))])

    win = make_window(args.title, 980, 460)
    root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
    if args.text:
        summary = Gtk.Label(label=args.text)
        summary.set_line_wrap(True)
        summary.set_halign(Gtk.Align.START)
        root.pack_start(summary, False, False, 0)

    paned = Gtk.Paned(orientation=Gtk.Orientation.HORIZONTAL)
    paned.set_position(560)

    left = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
    sw = Gtk.ScrolledWindow()
    tv = Gtk.TreeView(model=model)
    tv.get_selection().set_mode(Gtk.SelectionMode.SINGLE)
    for i, name in enumerate(cols):
        renderer = Gtk.CellRendererText()
        renderer.set_property("ellipsize", Pango.EllipsizeMode.END)
        column = Gtk.TreeViewColumn(name, renderer, text=i + 1)
        column.set_resizable(True)
        column.set_min_width(60)
        tv.append_column(column)
    sw.add(tv)
    left.pack_start(sw, True, True, 0)
    left.pack_start(button_box([
        (args.props or "Properties", lambda _b: show_props(win, paned, right, rows, tv, model, labels, prop_idx, args)),
        (args.close or "Close", lambda _b: accept()),
    ]), False, False, 0)
    paned.pack1(left, True, False)

    right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
    paned.pack2(right, True, False)

    root.pack_start(paned, True, True, 0)
    win.add(root)
    tv.connect("row-activated", lambda _v, _p, _c: show_props(
        win, paned, right, rows, tv, model, labels, prop_idx, args))
    win.show_all()
    Gtk.main()
    return STATE["code"]


def show_props(win, paned, right, rows, tv, model, labels, prop_idx, args):
    it = tv.get_selection().get_selected()[1]
    if it is None:
        return
    idx = model.get_value(it, 0)
    row = rows[idx]
    for child in list(right.get_children()):
        right.remove(child)
    body = "\n".join(
        f"{label.strip()}: {row[prop_idx[n]] if n < len(prop_idx) else ''}"
        for n, label in enumerate(labels) if label.strip())
    sw, _tv = scrolled_text(body)
    sw.set_min_content_height(320)
    right.pack_start(sw, True, True, 0)
    right.pack_start(button_box([
        (args.back or "Back", lambda _b: paned.set_position(980)),
        (args.close or "Close", lambda _b: accept()),
    ]), False, False, 0)
    right.show_all()
    paned.set_position(100)


def show_entry_edit(args):
    labels = (args.labels or "Title|Linux|Initrd|Extra").split("|")
    defaults = sys.stdin.read().splitlines()
    defaults += [""] * (4 - len(defaults))
    win = make_window(args.title, 660, 500)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
    if args.text:
        lbl = Gtk.Label(label=args.text)
        lbl.set_line_wrap(True)
        lbl.set_halign(Gtk.Align.START)
        box.pack_start(lbl, False, False, 0)

    entries = []
    for i in range(3):
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        row.pack_start(Gtk.Label(label=labels[i] if i < len(labels) else f"Field {i+1}"),
                       False, False, 0)
        ent = Gtk.Entry()
        ent.set_text(defaults[i])
        row.pack_start(ent, True, True, 0)
        entries.append(ent)
        box.pack_start(row, False, False, 0)
    box.pack_start(Gtk.Label(label=labels[3] if len(labels) > 3 else "Extra"),
                   False, False, 0)
    sw, extra = scrolled_text(defaults[3], editable=True, wrap=False)
    box.pack_start(sw, True, True, 0)

    def save(_btn=None):
        accept("\n".join(e.get_text() for e in entries) + "\n" +
               extra.get_buffer().get_text(
                   extra.get_buffer().get_start_iter(),
                   extra.get_buffer().get_end_iter(), False))

    box.pack_start(button_box([
        (args.no or "Cancel", lambda _b: cancel()),
        (args.yes or "OK", save),
    ]), False, False, 0)
    win.add(box)
    win.show_all()
    Gtk.main()
    if STATE["code"] == 0:
        vals = STATE["out"].split("\n", 3)
        vals += [""] * (4 - len(vals))
        vals[3] = vals[3].replace("\n", "\\n")
        print("\x1f".join(vals[:4]))
    return STATE["code"]


def main():
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("command")
    parser.add_argument("--title", default="")
    parser.add_argument("--text", default="")
    parser.add_argument("--default", default="")
    parser.add_argument("--mode", default="")
    parser.add_argument("--filter", default="")
    parser.add_argument("--cols", default="")
    parser.add_argument("--labels", default="")
    parser.add_argument("--props", default="")
    parser.add_argument("--back", default="")
    parser.add_argument("--yes", default="")
    parser.add_argument("--no", default="")
    parser.add_argument("--close", default="")
    parser.add_argument("--width", type=int, default=600)
    parser.add_argument("--height", type=int, default=400)
    args = parser.parse_args()
    cmd = args.command
    if cmd in ("info", "error"):
        return show_message(args, cmd == "error")
    if cmd == "confirm":
        return show_confirm(args)
    if cmd == "entry":
        return show_entry(args)
    if cmd == "file":
        return show_file(args)
    if cmd == "list":
        return show_list(args)
    if cmd == "efi-browser":
        return show_efi_browser(args)
    if cmd == "entry-edit":
        return show_entry_edit(args)
    print(f"[gtk-dialogs] unknown command: {cmd}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
