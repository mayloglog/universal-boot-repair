#!/usr/bin/env python3
"""Self-drawn GTK3 main panel for universal-boot-repair.

Self-drawn GTK3 main window (PyGObject), the sole GUI backend; the
UEFI / GRUB view switch can be placed directly in the top header of the
left pane (BOOTICE-style) instead of the bottom button bar.

Configuration is passed as a NUL-delimited key/value file so that localized
strings, newlines and shell metacharacters need no escaping:
    key1\\0value1\\0key2\\0value2\\0...

On exit, prints the form values joined by '|'
and returns 11 (add) or 1 (cancel). Cancel/Escape discards staged boot
manager / GRUB changes so staged deletions are restored.
"""

import os
import re
import shlex
import subprocess
import sys
import tempfile

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

SEP = "\0"
UNIT = "\x1f"
BOOT_RE = re.compile(r"Boot[0-9A-Fa-f]{4}")


def load_config(path):
    raw = open(path, "rb").read().split(b"\0")
    cfg = {}
    for i in range(0, len(raw) - 1, 2):
        val = raw[i + 1].decode("utf-8", "replace")
        # Message catalogs use literal \n for line breaks.
        cfg[raw[i].decode("utf-8", "replace")] = val.replace("\\n", "\n")
    return cfg


def get_list(cfg, key):
    val = cfg.get(key, "")
    return [x for x in val.split(UNIT) if x] if val else []


def get_lines(cfg, key):
    return [x for x in cfg.get(key, "").splitlines() if x]


def run_cmd(cmd, shell=False, env=None):
    try:
        p = subprocess.run(
            cmd, shell=shell, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, check=False, env=env,
        )
        return p.returncode, (p.stdout or "").strip()
    except OSError as exc:
        return 1, str(exc)


def parse_nul(raw):
    data = raw.split("\0")
    return {data[i]: data[i + 1] for i in range(0, len(data) - 1, 2)}


def spawn_cmd(cmd):
    """Launch an auxiliary GTK3 dialog without blocking the GTK loop."""
    try:
        proc = subprocess.Popen(cmd, shell=True, env=os.environ.copy())
        GLib.child_watch_add(GLib.PRIORITY_DEFAULT, proc.pid, lambda _pid, _status: None)
    except OSError:
        pass


class BootRepairPanel(Gtk.Window):
    def __init__(self, cfg):
        super().__init__(title=cfg.get("title", "boot-repair"))
        self.cfg = cfg
        self.lib_dir = cfg.get("lib_dir", os.path.dirname(os.path.abspath(__file__)))
        self.left_mode = cfg.get("left_mode", "uefi")
        self.rc = 1
        self.boot_ids = []
        self.grub_titles = []
        self.esp_dev = cfg.get("esp_dev", "")
        self._hidden_inhibit = False
        self.esp_devices = get_list(cfg, "esp_devices")
        self.esp_labels = get_list(cfg, "esp_labels")
        self.set_default_size(1220, 720)
        self.set_position(Gtk.WindowPosition.CENTER)

        self._install_css()
        self.connect("delete-event", self._on_close)
        self.connect("key-press-event", self._on_key)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.add(root)

        paned = Gtk.Paned(orientation=Gtk.Orientation.HORIZONTAL, wide_handle=False)
        paned.set_position(380)
        root.pack_start(paned, True, True, 0)
        paned.pack1(self._build_left(), False, False)
        paned.pack2(self._build_right(), True, True)

        root.pack_end(self._build_bottom(), False, False, 0)
        self.show_all()
        self._load_left(self.left_mode)
        if self.esp_dev:
            self.esp_label.set_text(self.cfg.get("efi_pick_current", "") % self.esp_dev)

    def _install_css(self):
        css = b"""
        .ubr-tab { border-radius: 3px; padding: 3px 12px; }
        .ubr-tab:checked {
            background-color: @theme_selected_bg_color;
            color: @theme_selected_fg_color;
            font-weight: bold;
        }
        .ubr-compact { padding: 2px 8px; }
        .ubr-inline { color: @theme_text_color; }
        .ubr-deleted { color: @theme_insensitive_fg_color; }
        """
        try:
            provider = Gtk.CssProvider()
            provider.load_from_data(css)
            Gtk.StyleContext.add_provider_for_screen(
                Gdk.Screen.get_default(), provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
            )
        except Exception:
            pass

    # ---------- left pane: title + red-box UEFI/GRUB tabs + entry list ----------
    def _build_left(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        box.set_size_request(380, -1)

        head = Gtk.Label()
        head.set_markup("<b>%s</b>" % GLib.markup_escape_text(self.cfg.get("left_title", "")))
        head.set_xalign(0.0)
        head.set_margin_start(8)
        head.set_margin_top(6)
        head.set_margin_bottom(4)
        box.pack_start(head, False, False, 0)

        # Red-box position: UEFI / GRUB switch right above the entry list.
        tabs = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        tabs.set_margin_start(8)
        tabs.set_margin_end(8)
        tabs.set_margin_bottom(4)
        self.tab_uefi = Gtk.ToggleButton(label=self.cfg.get("tab_uefi", "UEFI"))
        self.tab_grub = Gtk.ToggleButton(label=self.cfg.get("tab_grub", "GRUB"))
        for btn in (self.tab_uefi, self.tab_grub):
            btn.set_property("draw-indicator", False)
            btn.get_style_context().add_class("ubr-tab")
            btn.set_size_request(66, 26)
            tabs.pack_start(btn, False, False, 0)
        tabs.pack_start(Gtk.Label(label=" " + self.cfg.get("left_col", "")), False, False, 0)
        self.tab_uefi.connect("toggled", self._on_tab_toggled, "uefi")
        self.tab_grub.connect("toggled", self._on_tab_toggled, "grub")
        btn_esp = Gtk.Button(label=self.cfg.get("btn_pick_esp", "EFI"))
        btn_esp.set_size_request(98, 26)
        btn_esp.get_style_context().add_class("ubr-compact")
        btn_esp.connect("clicked", self._on_pick_esp)
        tabs.pack_end(btn_esp, False, False, 0)
        box.pack_start(tabs, False, False, 0)

        self.esp_label = Gtk.Label()
        self.esp_label.set_xalign(0.0)
        self.esp_label.set_margin_start(8)
        self.esp_label.set_margin_end(8)
        self.esp_label.set_margin_bottom(3)
        self.esp_label.set_line_wrap(True)
        box.pack_start(self.esp_label, False, False, 0)

        # GRUB-only visibility switch (shown / hide boot menu).
        hidden_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        hidden_row.set_margin_start(8)
        hidden_row.set_margin_end(8)
        hidden_row.set_margin_bottom(4)
        self.hidden_label = Gtk.Label(label=self.cfg.get("bm_hide_menu", "Hide GRUB menu"))
        self.hidden_label.set_xalign(0.0)
        self.hidden_switch = Gtk.Switch()
        self.hidden_switch.set_active(False)
        self.hidden_switch.connect("state-set", self._on_hidden_toggled)
        hidden_row.pack_start(self.hidden_label, False, False, 0)
        hidden_row.pack_end(self.hidden_switch, False, False, 0)
        box.pack_start(hidden_row, False, False, 0)
        self.hidden_row = hidden_row

        self.store = Gtk.ListStore(str, bool)
        self.tree = Gtk.TreeView(model=self.store)
        self.tree.set_headers_visible(False)
        renderer = Gtk.CellRendererText()
        self.tree.append_column(Gtk.TreeViewColumn(
            self.cfg.get("left_col", ""), renderer, text=0, strikethrough=1))
        self.tree.get_selection().set_mode(Gtk.SelectionMode.SINGLE)
        self.tree.connect("row-activated", self._on_row_activated)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.add(self.tree)
        box.pack_start(scroll, True, True, 0)
        return box

    def _set_tab_active(self, mode):
        self.tab_uefi.set_active(mode == "uefi")
        self.tab_grub.set_active(mode == "grub")

    def _on_tab_toggled(self, button, mode):
        if button.get_active() and self.left_mode != mode:
            self.left_mode = mode
            self._load_left(mode)

    def esp_env(self):
        env = os.environ.copy()
        if self.esp_dev and self.esp_dev != "-":
            env["UBR_ESP_DEV"] = self.esp_dev
        else:
            env.pop("UBR_ESP_DEV", None)
        return env

    def _load_left(self, mode):
        self.store.clear()
        self.boot_ids = []
        self.grub_titles = []
        self._set_tab_active(mode)
        env = self.esp_env()
        self.hidden_row.set_visible(mode == "grub")
        if mode == "grub":
            script = os.path.join(self.lib_dir, "grub-menu.sh")
            if os.path.exists(script):
                rc, out = run_cmd([script, "current-hidden"], env=env)
                self._hidden_inhibit = True
                try:
                    self.hidden_switch.set_active(rc == 0 and out.strip() == "1")
                finally:
                    self._hidden_inhibit = False
        entries = []
        del_tag = " · " + self.cfg.get("bm_deleted_tag", "")
        if mode == "uefi":
            script = os.path.join(self.lib_dir, "efi-bootmgr.sh")
            if os.path.isdir("/sys/firmware/efi") and os.path.exists(script):
                rc, out = run_cmd([script, "list"], env=env)
                if rc == 0 and out:
                    for line in out.splitlines():
                        parts = line.split("\t")
                        if len(parts) < 2 or not parts[0]:
                            continue
                        num, title = parts[0], parts[1]
                        deleted = len(parts) > 4 and parts[4].strip() == "1"
                        label = "%s · %s" % (num, title)
                        if not entries and not deleted:
                            label += " · " + self.cfg.get("bm_default_tag", "")
                        if deleted:
                            label += del_tag
                        entries.append((label, deleted))
                        self.boot_ids.append(num)
            if not entries:
                entries = [(x, False) for x in get_lines(self.cfg, "left_entries_uefi")]
        elif mode == "grub":
            script = os.path.join(self.lib_dir, "grub-menu.sh")
            tag = self.cfg.get("grub_entry_tag", "GRUB")
            if os.path.exists(script):
                rc, out = run_cmd([script, "list-tsv"], env=env)
                if rc != 0 or not out.strip():
                    hint = (out.strip().splitlines()[0] if out.strip()
                            else self.cfg.get("grub_no_cfg", "No grub.cfg found"))
                    entries = [("! " + hint, False)]
                else:
                    for line in out.splitlines():
                        parts = line.split("\t")
                        if len(parts) < 2 or not parts[0].strip():
                            continue
                        title, is_default = parts[0], parts[1]
                        deleted = len(parts) > 2 and parts[2].strip() == "1"
                        self.grub_titles.append(title)
                        label = "%s · %s" % (tag, title)
                        if is_default.strip() == "1" and not deleted:
                            label += " · " + self.cfg.get("bm_default_tag", "")
                        if deleted:
                            label += del_tag
                        entries.append((label, deleted))
            if not entries:
                entries = [(x, False) for x in get_lines(self.cfg, "left_entries_grub")]
        for text, deleted in entries:
            self.store.append([text, deleted])
        if entries:
            self.tree.get_selection().select_path(Gtk.TreePath(0))

    def _selected_boot(self):
        model, it = self.tree.get_selection().get_selected()
        if it is None:
            return ""
        text = model.get_value(it, 0)
        m = BOOT_RE.search(text)
        return m.group(0) if m else ""

    def _selected_grub(self):
        model, it = self.tree.get_selection().get_selected()
        if it is None:
            return ""
        idx = self.store.get_path(it).get_indices()[0]
        if 0 <= idx < len(self.grub_titles):
            return self.grub_titles[idx]
        return ""

    def _set_esp_combo(self, device):
        if len(self.combos) < 2:
            return
        combo = self.combos[1]
        opts = self.part_opts
        desc = ""
        if device:
            for opt in opts:
                if opt.startswith(device + "  "):
                    desc = opt
                    break
        elif opts:
            desc = opts[0]
        if desc and desc in opts:
            combo.set_active(opts.index(desc))
        elif hasattr(combo, "get_child"):
            combo.get_child().set_text(desc)

    # ---------- EFI partition picker + double-click detail editing ----------
    def _on_pick_esp(self, _btn):
        if not self.esp_devices:
            self._message(self.cfg.get("efi_pick_title", ""),
                          self.cfg.get("efi_pick_none", ""))
            return
        dlg = Gtk.Dialog(
            title=self.cfg.get("efi_pick_title", ""), transient_for=self,
            modal=True,
        )
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        content = dlg.get_content_area()
        prompt = Gtk.Label(label=self.cfg.get("efi_pick_prompt", ""))
        prompt.set_line_wrap(True)
        prompt.set_xalign(0.0)
        prompt.set_margin_start(12)
        prompt.set_margin_end(12)
        prompt.set_margin_top(10)
        combo = Gtk.ComboBoxText()
        for label in self.esp_labels:
            combo.append_text(label)
        try:
            current = self.esp_devices.index(self.esp_dev)
        except ValueError:
            current = 0
        combo.set_active(current)
        combo.set_margin_start(12)
        combo.set_margin_end(12)
        combo.set_margin_bottom(10)
        combo.set_size_request(440, -1)
        content.pack_start(prompt, False, False, 0)
        content.pack_start(combo, False, False, 0)
        dlg.show_all()
        resp = dlg.run()
        idx = combo.get_active()
        dlg.destroy()
        if resp != Gtk.ResponseType.OK or idx < 0:
            return
        dev = self.esp_devices[idx] if idx < len(self.esp_devices) else "-"
        if dev == "-":
            dev = ""
        self.esp_dev = dev
        if dev:
            rc, summary = run_cmd([os.path.join(self.lib_dir, "esp-target.sh"),
                                   "summary", dev])
            self.summary_label.set_text(
                summary if rc == 0 and summary else self.cfg.get("left_summary", ""))
            self.esp_label.set_text(self.cfg.get("efi_pick_current", "") % dev)
        else:
            self.summary_label.set_text(self.cfg.get("left_summary", ""))
            self.esp_label.set_text("")
        self._set_esp_combo(dev)
        self._load_left(self.left_mode)

    def _on_row_activated(self, tree, path, _col):
        idx = path.get_indices()[0]
        if self.left_mode == "grub":
            if 0 <= idx < len(self.grub_titles):
                self._show_grub_detail(self.grub_titles[idx])
        elif 0 <= idx < len(self.boot_ids):
            self._show_uefi_detail(self.boot_ids[idx])

    def _show_uefi_detail(self, boot_id):
        rc, out = run_cmd([os.path.join(self.lib_dir, "efi-bootmgr.sh"), "list"],
                          env=self.esp_env())
        if rc != 0:
            self._message(self.cfg.get("efi_detail_title", ""), out)
            return
        for line in out.splitlines():
            parts = line.split("\t")
            if parts and parts[0] == boot_id:
                title = parts[1] if len(parts) > 1 else ""
                active = parts[2] if len(parts) > 2 else "0"
                path = parts[3] if len(parts) > 3 else ""
                body = self.cfg.get("efi_detail_body", "") % (
                    boot_id, title,
                    self.cfg.get("efi_bm_default_tag", "") if active == "1" else "-",
                    path,
                )
                self._message(self.cfg.get("efi_detail_title", ""), body)
                return

    def _show_grub_detail(self, title):
        script = os.path.join(self.lib_dir, "grub-menu.sh")
        rc, raw = run_cmd([script, "detail", title], env=self.esp_env())
        if rc != 0:
            self._message(self.cfg.get("efi_grub_detail_title", ""),
                          self.cfg.get("efi_grub_detail_failed", "") % raw)
            return
        d = parse_nul(raw)
        if "CONFIG" not in d:
            self._message(self.cfg.get("efi_grub_detail_title", ""),
                          self.cfg.get("efi_grub_detail_no_cfg", ""))
            return
        dlg = Gtk.Dialog(
            title=self.cfg.get("efi_grub_detail_title", ""), transient_for=self,
            modal=True,
        )
        dlg.set_default_size(640, 480)
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        content = dlg.get_content_area()
        info = Gtk.Label(label=self.cfg.get("efi_grub_detail_config", "") % (
            d.get("CONFIG", ""), d.get("START", "?"), d.get("END", "?")))
        info.set_xalign(0.0)
        info.set_line_wrap(True)
        info.set_margin_start(12)
        info.set_margin_end(12)
        info.set_margin_top(10)
        content.pack_start(info, False, False, 0)

        entries = {}
        for key, label_key in (("TITLE", "efi_grub_detail_name"),
                               ("LINUX", "efi_grub_detail_linux"),
                               ("INITRD", "efi_grub_detail_initrd")):
            lbl = Gtk.Label(label=self.cfg.get(label_key, ""))
            lbl.set_xalign(0.0)
            lbl.set_margin_start(12)
            content.pack_start(lbl, False, False, 2)
            ent = Gtk.Entry(text=d.get(key, ""))
            ent.set_margin_start(12)
            ent.set_margin_end(12)
            content.pack_start(ent, False, False, 4)
            entries[key] = ent

        lbl = Gtk.Label(label=self.cfg.get("efi_grub_detail_extra", ""))
        lbl.set_xalign(0.0)
        lbl.set_margin_start(12)
        content.pack_start(lbl, False, False, 2)
        tv = Gtk.TextView()
        tv.set_size_request(-1, 120)
        tv.set_margin_start(12)
        tv.set_margin_end(12)
        tv.set_margin_bottom(8)
        try:
            tv.set_property("monospace", True)
        except Exception:
            pass
        tv.get_buffer().set_text(d.get("EXTRA", ""))
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.add(tv)
        content.pack_start(scroll, True, True, 0)

        dlg.show_all()
        resp = dlg.run()
        if resp != Gtk.ResponseType.OK:
            dlg.destroy()
            return
        buf = tv.get_buffer()
        extra = buf.get_text(buf.get_start_iter(), buf.get_end_iter(), True)
        d["OLD_TITLE"] = d.get("TITLE", title)
        d["TITLE"] = entries["TITLE"].get_text().strip()
        d["LINUX"] = entries["LINUX"].get_text().strip()
        d["INITRD"] = entries["INITRD"].get_text().strip()
        d["EXTRA"] = extra
        dlg.destroy()
        if not d["TITLE"]:
            self._message(self.cfg.get("efi_grub_detail_title", ""),
                          self.cfg.get("efi_bm_no_selection", ""))
            return

        fd, path = tempfile.mkstemp(prefix="boot-repair-entry.", suffix=".nul")
        try:
            with os.fdopen(fd, "wb") as fh:
                for key, val in d.items():
                    fh.write(key.encode("utf-8") + b"\0" +
                             val.encode("utf-8") + b"\0")
            rc2, out2 = run_cmd([script, "edit-entry", path], env=self.esp_env())
        finally:
            try:
                os.unlink(path)
            except OSError:
                pass
        fmt = "efi_grub_detail_saved" if rc2 == 0 else "efi_grub_detail_failed"
        self._message(self.cfg.get("efi_grub_detail_title", ""),
                      self.cfg.get(fmt, "%s") % out2)
        self._load_left(self.left_mode)

    # ---------- right pane: intro + form ----------
    def _build_right(self):
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        box.set_margin_start(12)
        box.set_margin_end(12)
        box.set_margin_top(6)
        box.set_margin_bottom(6)
        scroll.add(box)

        intro = Gtk.Label(label=self.cfg.get("intro", ""))
        intro.set_xalign(0.0)
        intro.set_line_wrap(True)
        intro.set_selectable(True)
        box.pack_start(intro, False, False, 0)

        summary = self.cfg.get("left_summary", "")
        self.summary_label = Gtk.Label(label=summary)
        self.summary_label.set_xalign(0.0)
        self.summary_label.set_line_wrap(True)
        self.summary_label.get_style_context().add_class("ubr-inline")
        box.pack_start(self.summary_label, False, False, 0)

        self.combos = []
        part_labels = get_list(self.cfg, "part_labels")
        self.part_labels = part_labels
        part_defaults = get_list(self.cfg, "part_defaults")
        opts = get_list(self.cfg, "part_opts")
        self.part_opts = opts
        for idx, label in enumerate(part_labels):
            default = part_defaults[idx] if idx < len(part_defaults) else ""
            combo = self._make_combo(opts, default, editable=True)
            self.combos.append(combo)
            box.pack_start(self._row(label, combo), False, False, 2)

        specs = [
            ("inline_mode", "mode_label", "mode_opts", "mode_default"),
            ("inline_action", "action_label", "action_opts", "action_default"),
            ("inline_cfg", "cfg_label", "cfg_opts", "cfg_default"),
        ]
        for inline_key, label_key, opts_key, default_key in specs:
            inline = self.cfg.get(inline_key, "")
            if inline:
                lbl = Gtk.Label(label=inline)
                lbl.set_xalign(0.0)
                lbl.set_line_wrap(True)
                lbl.get_style_context().add_class("ubr-inline")
                box.pack_start(lbl, False, False, 2)
            combo = self._make_combo(
                get_list(self.cfg, opts_key), self.cfg.get(default_key, ""))
            self.combos.append(combo)
            box.pack_start(self._row(self.cfg.get(label_key, ""), combo), False, False, 2)

        help_inline = self.cfg.get("inline_help", "")
        if help_inline:
            lbl = Gtk.Label(label=help_inline)
            lbl.set_xalign(0.0)
            lbl.set_line_wrap(True)
            lbl.get_style_context().add_class("ubr-inline")
            box.pack_start(lbl, False, False, 4)

        btn_scan = Gtk.Button(label=self.cfg.get("btn_scan", ""))
        btn_scan.set_size_request(220, 28)
        btn_scan.connect("clicked", self._on_aux, "cmd_scan")
        center = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        center.pack_start(btn_scan, True, False, 0)
        box.pack_start(center, False, False, 4)

        for key, cmd_key in (("btn_help", "cmd_help"), ("btn_efi_entries", "cmd_efi")):
            btn = Gtk.Button(label=self.cfg.get(key, ""))
            btn.connect("clicked", self._on_aux, cmd_key)
            box.pack_start(btn, False, False, 4)

        return scroll

    @staticmethod
    def _row(label, widget):
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        lbl = Gtk.Label(label=label)
        lbl.set_xalign(0.0)
        lbl.set_size_request(160, -1)
        row.pack_start(lbl, False, False, 0)
        widget.set_hexpand(True)
        row.pack_start(widget, True, True, 0)
        return row

    @staticmethod
    def _make_combo(options, default, editable=False):
        combo = Gtk.ComboBoxText.new_with_entry() if editable else Gtk.ComboBoxText()
        for opt in options:
            combo.append_text(opt)
        if default and default in options:
            combo.set_active(options.index(default))
        elif editable and default:
            combo.get_child().set_text(default)
        elif options:
            combo.set_active(0)
        return combo

    def _field_values(self):
        vals = []
        for combo in self.combos:
            vals.append(combo.get_active_text() or "")
        return vals

    def _on_aux(self, _button, cmd_key):
        cmd = self.cfg.get(cmd_key, "")
        if not cmd:
            return
        if cmd_key == "cmd_efi":
            vals = self._field_values()[:4]
            for i, val in enumerate(vals):
                cmd = cmd.replace("{%d}" % i, shlex.quote(val))
        spawn_cmd(cmd)

    # ---------- bottom toolbar ----------
    def _build_bottom(self):
        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        bar.set_margin_start(6)
        bar.set_margin_end(6)
        bar.set_margin_top(6)
        bar.set_margin_bottom(6)

        specs = [
            ("bm_up", 54, self._on_bm_up),
            ("bm_down", 54, self._on_bm_down),
            ("bm_default", 64, self._on_bm_default),
            ("bm_delete", 54, self._on_bm_delete),
            ("bm_timeout", 64, self._on_bm_timeout),
            ("bm_update_grub", 126, self._on_bm_commit),
        ]
        for key, width, handler in specs:
            btn = Gtk.Button(label=self.cfg.get(key, ""))
            btn.set_size_request(width, 28)
            btn.get_style_context().add_class("ubr-compact")
            btn.connect("clicked", handler)
            bar.pack_start(btn, False, False, 0)

        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        bar.pack_start(spacer, True, True, 0)

        for key, width, handler in (("btn_backup", 130, self._on_backup),
                                    ("btn_restore", 130, self._on_restore),
                                    ("btn_rebuild_efi", 110, self._on_rebuild_efi)):
            btn = Gtk.Button(label=self.cfg.get(key, ""))
            btn.set_size_request(width, 28)
            btn.get_style_context().add_class("ubr-compact")
            btn.connect("clicked", handler)
            bar.pack_start(btn, False, False, 0)

        spacer2 = Gtk.Box()
        spacer2.set_hexpand(True)
        bar.pack_start(spacer2, True, True, 0)

        for key, code, width in (("btn_cancel", 1, 96),
                                 ("btn_add", 11, 190)):
            btn = Gtk.Button(label=self.cfg.get(key, ""))
            btn.set_size_request(width, 28)
            btn.connect("clicked", self._on_finish, code)
            bar.pack_start(btn, False, False, 0)
        return bar

    def _on_hidden_toggled(self, _switch, state):
        if self._hidden_inhibit:
            return False
        self._run_stage(self.cfg.get("bm_hide_menu", ""),
                        "grub-menu.sh", "stage-hidden", "1" if state else "0")
        return False

    # ---------- native UEFI / GRUB actions ----------
    def _message(self, title, text):
        dlg = Gtk.MessageDialog(
            transient_for=self, flags=0, message_type=Gtk.MessageType.INFO,
            buttons=Gtk.ButtonsType.OK, text=title,
        )
        dlg.format_secondary_text(text)
        dlg.run()
        dlg.destroy()

    def _check_selection(self):
        if self.left_mode == "uefi":
            sel = self._selected_boot()
        elif self.left_mode == "grub":
            sel = self._selected_grub()
        else:
            sel = ""
        if not sel:
            self._message(self.cfg.get("bm_title", ""), self.cfg.get("bm_no_selection", ""))
            return ""
        return sel

    def _run_stage(self, label, script_name, *args):
        script = os.path.join(self.lib_dir, script_name)
        rc, out = run_cmd([script] + list(args), env=self.esp_env())
        fmt = "bm_ok" if rc == 0 else "bm_fail"
        self._message(self.cfg.get("bm_title", ""), self.cfg.get(fmt, "%s") % (label, out))
        self._load_left(self.left_mode)

    def _on_bm_up(self, _btn):
        sel = self._check_selection()
        if sel:
            script = "efi-bootmgr.sh" if self.left_mode == "uefi" else "grub-menu.sh"
            self._run_stage(self.cfg.get("bm_up", ""), script, "stage-move", sel, "-1")

    def _on_bm_down(self, _btn):
        sel = self._check_selection()
        if sel:
            script = "efi-bootmgr.sh" if self.left_mode == "uefi" else "grub-menu.sh"
            self._run_stage(self.cfg.get("bm_down", ""), script, "stage-move", sel, "1")

    def _on_bm_default(self, _btn):
        sel = self._check_selection()
        if sel:
            script = "efi-bootmgr.sh" if self.left_mode == "uefi" else "grub-menu.sh"
            self._run_stage(self.cfg.get("bm_default", ""), script, "stage-default", sel)

    def _on_bm_delete(self, _btn):
        sel = self._check_selection()
        if not sel:
            return
        dlg = Gtk.MessageDialog(
            transient_for=self, flags=Gtk.DialogFlags.MODAL,
            message_type=Gtk.MessageType.QUESTION,
            buttons=Gtk.ButtonsType.NONE,
            text=self.cfg.get("bm_delete_title", ""),
        )
        dlg.format_secondary_text(self.cfg.get("bm_delete_prompt", "") % sel)
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        dlg.set_default_response(Gtk.ResponseType.CANCEL)
        resp = dlg.run()
        dlg.destroy()
        if resp != Gtk.ResponseType.OK:
            return
        script = "efi-bootmgr.sh" if self.left_mode == "uefi" else "grub-menu.sh"
        self._run_stage(self.cfg.get("bm_delete", ""), script, "stage-delete", sel)

    def _on_bm_timeout(self, _btn):
        if self.left_mode == "uefi":
            rc, cur = run_cmd(["efibootmgr"])
            m = re.search(r"^Timeout:\s*(\d+)", cur, re.M) if rc == 0 else None
            cur = m.group(1) if m else "0"
            title = self.cfg.get("bm_timeout_title", "")
            prompt = self.cfg.get("bm_timeout_prompt", "")
            script_name = "efi-bootmgr.sh"
        else:
            script = os.path.join(self.lib_dir, "grub-menu.sh")
            rc, cur = run_cmd([script, "current-timeout"], env=self.esp_env())
            cur = cur.strip() if rc == 0 and cur.strip().isdigit() else "0"
            title = self.cfg.get("bm_grub_timeout_title", "")
            prompt = self.cfg.get("bm_grub_timeout_prompt", "")
            script_name = "grub-menu.sh"
        dlg = Gtk.Dialog(
            title=title, transient_for=self,
            flags=Gtk.DialogFlags.MODAL,
        )
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        content = dlg.get_content_area()
        label = Gtk.Label(label=prompt % cur)
        label.set_line_wrap(True)
        label.set_xalign(0.0)
        label.set_margin_start(12)
        label.set_margin_end(12)
        label.set_margin_top(10)
        entry = Gtk.Entry(text=cur)
        entry.set_margin_start(12)
        entry.set_margin_end(12)
        entry.set_margin_bottom(10)
        content.pack_start(label, False, False, 0)
        content.pack_start(entry, False, False, 0)
        dlg.show_all()
        resp = dlg.run()
        ans = entry.get_text().strip()
        dlg.destroy()
        if resp != Gtk.ResponseType.OK:
            return
        if not ans.isdigit() or int(ans) > 65535:
            self._message(self.cfg.get("bm_title", ""),
                          self.cfg.get("bm_bad_timeout", "") % ans)
            return
        self._run_stage(self.cfg.get("bm_timeout", ""), script_name, "stage-timeout", ans)

    def _default_backup_dir(self):
        user = os.environ.get("SUDO_USER", "")
        if user and user != "root":
            home = os.path.expanduser("~" + user)
            if os.path.isdir(home):
                return home
        for cand in ("/home", "/mnt", "/media", "/var/lib"):
            if os.path.isdir(cand):
                return cand
        return "/"

    def _choose_backup_dir(self, entry):
        dlg = Gtk.FileChooserDialog(
            title=self.cfg.get("bm_disable_esp_dir", ""), transient_for=self,
            action=Gtk.FileChooserAction.SELECT_FOLDER,
        )
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        cur = entry.get_text().strip()
        if os.path.isdir(cur):
            dlg.set_current_folder(cur)
        else:
            dlg.set_current_folder(self._default_backup_dir())
        resp = dlg.run()
        path = dlg.get_filename() or ""
        dlg.destroy()
        if resp == Gtk.ResponseType.OK and path:
            entry.set_text(path)

    def _ask_disable_esp(self):
        """Ask whether to back up and remove ESP boot files along with NVRAM deletion.

        Returns (proceed, backup_dir). backup_dir is empty when the user opts
        for NVRAM-only deletion.
        """
        dlg = Gtk.Dialog(
            title=self.cfg.get("bm_disable_esp_title", ""), transient_for=self,
            flags=Gtk.DialogFlags.MODAL,
        )
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        content = dlg.get_content_area()
        content.set_spacing(8)
        content.set_margin_start(14)
        content.set_margin_end(14)
        content.set_margin_top(12)
        content.set_margin_bottom(12)

        prompt = Gtk.Label(label=self.cfg.get("bm_disable_esp_prompt", ""))
        prompt.set_line_wrap(True)
        prompt.set_xalign(0.0)
        content.pack_start(prompt, False, False, 0)

        chk = Gtk.CheckButton(label=self.cfg.get("bm_disable_esp_check", ""))
        chk.set_active(True)
        content.pack_start(chk, False, False, 0)

        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        row.pack_start(Gtk.Label(label=self.cfg.get("bm_disable_esp_dir", "")),
                       False, False, 0)
        entry = Gtk.Entry(text=self._default_backup_dir())
        entry.set_hexpand(True)
        row.pack_start(entry, True, True, 0)
        browse = Gtk.Button(label=self.cfg.get("bm_disable_esp_browse", ""))
        browse.connect("clicked", lambda _b: self._choose_backup_dir(entry))
        row.pack_start(browse, False, False, 0)
        content.pack_start(row, False, False, 0)
        chk.connect("toggled", lambda c: row.set_sensitive(c.get_active()))
        dlg.show_all()
        resp = dlg.run()
        enabled = chk.get_active()
        backup_dir = entry.get_text().strip()
        dlg.destroy()
        if resp != Gtk.ResponseType.OK:
            return False, ""
        if enabled and (not backup_dir or not os.path.isdir(backup_dir)
                        or not os.access(backup_dir, os.W_OK)):
            self._message(self.cfg.get("bm_disable_esp_title", ""),
                          self.cfg.get("bm_disable_esp_need_dir", ""))
            return False, ""
        return True, (backup_dir if enabled else "")

    def _on_bm_commit(self, _btn):
        efi = os.path.join(self.lib_dir, "efi-bootmgr.sh")
        grub = os.path.join(self.lib_dir, "grub-menu.sh")
        out = ""
        nvram_note = ""
        # While editing another disk's ESP in GRUB view, never commit staged
        # local NVRAM changes left over from the UEFI view.
        if self.left_mode == "uefi" or not self.esp_dev:
            rc_p, pending = run_cmd([efi, "pending"])
            has_delete = rc_p == 0 and any(
                line.startswith("DELETE=") and len(line) > len("DELETE=")
                for line in pending.splitlines()
            )
            backup_dir = ""
            if has_delete:
                proceed, backup_dir = self._ask_disable_esp()
                if not proceed:
                    return
            cmd = [efi, "commit"]
            if backup_dir:
                cmd += ["--backup-dir", backup_dir]
            rc, out = run_cmd(cmd)
            if rc != 0:
                self._message(self.cfg.get("bm_commit_title", ""),
                              self.cfg.get("bm_commit_fail", "") % out)
                return
        else:
            rc_p, pending = run_cmd([efi, "pending"])
            if rc_p == 0 and any(
                line.strip().split("=", 1)[-1]
                for line in pending.splitlines()
                if line.startswith(("ORDER=", "TIMEOUT=", "DELETE="))
            ):
                nvram_note = self.cfg.get("bm_local_nvram_pending", "")
        rc2, out2 = run_cmd([grub, "commit"], env=self.esp_env())
        if rc2 != 0:
            self._message(self.cfg.get("bm_commit_title", ""),
                          self.cfg.get("bm_commit_fail", "") % out2)
            return
        summary = "\n".join(x for x in (out.strip(), out2.strip(), nvram_note) if x)
        self._message(self.cfg.get("bm_commit_title", ""),
                      self.cfg.get("bm_commit_ok", "") % summary)
        self._load_left(self.left_mode)

    # ---------- backup / restore ----------
    def _on_backup(self, _btn):
        dlg = Gtk.FileChooserDialog(
            title=self.cfg.get("backup_title", ""), transient_for=self,
            action=Gtk.FileChooserAction.SAVE,
        )
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        dlg.set_do_overwrite_confirmation(True)
        dlg.set_current_name(self.cfg.get("backup_default_name", "boot-repair-backup.tar.gz"))
        dlg.set_current_folder(os.path.expanduser("~"))
        resp = dlg.run()
        path = dlg.get_filename() or ""
        dlg.destroy()
        if resp != Gtk.ResponseType.OK or not path:
            return
        rc, out = run_cmd([os.path.join(self.lib_dir, "backup-restore.sh"),
                           "backup", path], env=self.esp_env())
        text = out if out else (
            self.cfg.get("backup_ok", "%s") % path if rc == 0 else
            self.cfg.get("backup_write_failed", "%s") % path)
        self._message(self.cfg.get("backup_title", ""), text)

    def _on_restore(self, _btn):
        dlg = Gtk.FileChooserDialog(
            title=self.cfg.get("backup_restore_title", ""), transient_for=self,
            action=Gtk.FileChooserAction.OPEN,
        )
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        filt = Gtk.FileFilter()
        filt.set_name("Backup archives (*.tar.gz, *.tgz, *.tar)")
        for pattern in ("*.tar.gz", "*.tgz", "*.tar"):
            filt.add_pattern(pattern)
        dlg.add_filter(filt)
        dlg.set_current_folder(os.path.expanduser("~"))
        resp = dlg.run()
        path = dlg.get_filename() or ""
        dlg.destroy()
        if resp != Gtk.ResponseType.OK or not path:
            return
        script = os.path.join(self.lib_dir, "backup-restore.sh")
        rc, info = run_cmd([script, "inspect", path], env=self.esp_env())
        if rc != 0:
            self._message(self.cfg.get("backup_restore_title", ""), info)
            return
        confirm = Gtk.MessageDialog(
            transient_for=self, flags=Gtk.DialogFlags.MODAL,
            message_type=Gtk.MessageType.WARNING, buttons=Gtk.ButtonsType.NONE,
            text=self.cfg.get("backup_restore_title", ""),
        )
        confirm.format_secondary_text(self.cfg.get("backup_restore_prompt", "") % info)
        confirm.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        confirm.set_default_response(Gtk.ResponseType.CANCEL)
        resp2 = confirm.run()
        confirm.destroy()
        if resp2 != Gtk.ResponseType.OK:
            return
        rc2, out = run_cmd([script, "restore", path], env=self.esp_env())
        text = out if out else (
            self.cfg.get("backup_restore_ok", "%s") % "" if rc2 == 0 else
            self.cfg.get("backup_restore_failed", "%s") % path)
        self._message(self.cfg.get("backup_restore_title", ""), text)
        self._load_left(self.left_mode)

    # ---------- rebuild lost EFI ----------
    def _browse_rebuild_source(self, entry, is_iso):
        title_key = "efi_rebuild_browse_iso" if is_iso else "efi_rebuild_browse_dir"
        dlg = Gtk.FileChooserDialog(
            title=self.cfg.get(title_key, ""), transient_for=self,
            action=Gtk.FileChooserAction.OPEN if is_iso
            else Gtk.FileChooserAction.SELECT_FOLDER,
        )
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        cur = entry.get_text().strip()
        if is_iso:
            filt = Gtk.FileFilter()
            filt.set_name("ISO (*.iso)")
            filt.add_pattern("*.iso")
            dlg.add_filter(filt)
            if os.path.isfile(cur):
                dlg.set_filename(cur)
        elif os.path.isdir(cur):
            dlg.set_current_folder(cur)
        if not dlg.get_filename() and not dlg.get_current_folder():
            dlg.set_current_folder(self._default_backup_dir())
        resp = dlg.run()
        path = dlg.get_filename() or ""
        dlg.destroy()
        if resp == Gtk.ResponseType.OK and path:
            entry.set_text(path)

    def _on_rebuild_efi(self, _btn):
        dlg = Gtk.Dialog(
            title=self.cfg.get("efi_rebuild_title", "Rebuild Linux EFI boot loader"),
            transient_for=self, flags=Gtk.DialogFlags.MODAL,
        )
        dlg.set_default_size(680, -1)
        dlg.add_buttons(
            self.cfg.get("btn_cancel", "Cancel"), Gtk.ResponseType.CANCEL,
            self.cfg.get("btn_ok", "OK"), Gtk.ResponseType.OK,
        )
        content = dlg.get_content_area()
        content.set_spacing(8)
        content.set_margin_start(14)
        content.set_margin_end(14)
        content.set_margin_top(12)
        content.set_margin_bottom(12)

        intro = Gtk.Label(label=self.cfg.get("efi_rebuild_prompt", ""))
        intro.set_xalign(0)
        intro.set_line_wrap(True)
        content.pack_start(intro, False, False, 0)

        def add_row(label_text, widget):
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            lbl = Gtk.Label(label=label_text)
            lbl.set_size_request(190, -1)
            lbl.set_xalign(0)
            lbl.set_line_wrap(True)
            row.pack_start(lbl, False, False, 0)
            row.pack_start(widget, True, True, 0)
            content.pack_start(row, False, False, 0)
            return row

        # Detected sources: LiveCD / host EFI first, user-selected ISO last.
        candidates = []
        rc, out = run_cmd([os.path.join(self.lib_dir, "efi-rebuild.sh"), "sources"])
        if rc == 0 and out:
            for line in out.splitlines():
                parts = line.split("\t")
                if len(parts) >= 2 and parts[0] in ("efi", "iso"):
                    candidates.append((parts[0], parts[1],
                                       parts[2] if len(parts) > 2 else parts[1]))
        default_efi = next((p for t, p, _ in candidates if t == "efi"), "")
        default_iso = next((p for t, p, _ in candidates if t == "iso"), "")

        src_combo = Gtk.ComboBoxText()
        src_combo.append("iso", self.cfg.get("efi_rebuild_source_iso", "LiveCD / installation ISO image"))
        src_combo.append("efi", self.cfg.get("efi_rebuild_source_efi", "EFI directory on a real machine / backup"))
        src_combo.set_active(1 if default_efi else 0)
        add_row(self.cfg.get("efi_rebuild_source_type", "EFI source"), src_combo)

        src_entry = Gtk.Entry(text=default_efi or default_iso)
        browse = Gtk.Button(label=self.cfg.get(
            "efi_rebuild_browse_iso" if src_combo.get_active_id() == "iso"
            else "efi_rebuild_browse_dir", "Browse..."))
        src_row = add_row(self.cfg.get("efi_rebuild_source_path", "Source path"), src_entry)
        src_row.pack_start(browse, False, False, 0)
        browse.connect("clicked", lambda _b: self._browse_rebuild_source(
            src_entry, src_combo.get_active_id() == "iso"))

        cand_combo = Gtk.ComboBoxText()
        cand_label = self.cfg.get("efi_rebuild_candidates", "Detected EFI sources")
        cand_combo.append("", cand_label)
        cand_map = {}
        for i, (t, p, desc) in enumerate(candidates, 1):
            cand_combo.append(p, "%s: %s" % (t.upper(), desc))
            cand_map[p] = t
        if default_efi:
            cand_combo.set_active(list(cand_map).index(default_efi) + 1)
        elif default_iso:
            cand_combo.set_active(list(cand_map).index(default_iso) + 1)
        add_row(cand_label, cand_combo)

        def _on_candidate(_c):
            path = cand_combo.get_active_id() or ""
            kind = cand_map.get(path)
            if kind:
                src_entry.set_text(path)
                src_combo.set_active(0 if kind == "iso" else 1)

        def _on_source_type(_c):
            is_iso = src_combo.get_active_id() == "iso"
            browse.set_label(self.cfg.get(
                "efi_rebuild_browse_iso" if is_iso else "efi_rebuild_browse_dir", "Browse..."))
            cur = src_entry.get_text().strip()
            if cand_map.get(cur) != ("iso" if is_iso else "efi"):
                src_entry.set_text(default_iso if is_iso else default_efi)

        cand_combo.connect("changed", _on_candidate)
        src_combo.connect("changed", _on_source_type)

        esp_combo = Gtk.ComboBoxText()
        idx = -1
        count = 0
        for i, dev in enumerate(self.esp_devices):
            if dev == "-":
                continue
            label = (self.esp_labels[i] if i < len(self.esp_labels) else dev)
            esp_combo.append(dev, label)
            if dev == self.esp_dev:
                idx = count
            count += 1
        if idx >= 0:
            esp_combo.set_active(idx)
        elif count > 0:
            esp_combo.set_active(0)
        add_row(self.cfg.get("efi_rebuild_esp_dev", "Target EFI partition"), esp_combo)

        label_entry = Gtk.Entry(text="linux")
        add_row(self.cfg.get("efi_rebuild_label", "Boot entry name"), label_entry)

        root_entry = Gtk.Entry()
        add_row(self.cfg.get("efi_rebuild_root", "Mounted Linux root (optional, reinstalls GRUB)"), root_entry)

        nvram_chk = Gtk.CheckButton(
            label=self.cfg.get("efi_rebuild_opt_nvram", "Create UEFI NVRAM boot entry"), active=True)
        removable_chk = Gtk.CheckButton(
            label=self.cfg.get("efi_rebuild_opt_removable", "Install EFI/BOOT/BOOTX64.EFI fallback"), active=True)
        content.pack_start(nvram_chk, False, False, 0)
        content.pack_start(removable_chk, False, False, 0)

        dlg.show_all()
        resp = dlg.run()
        src_type = src_combo.get_active_id() or "iso"
        src_path = src_entry.get_text().strip()
        esp_dev = esp_combo.get_active_id() or ""
        label = label_entry.get_text().strip() or "linux"
        root = root_entry.get_text().strip()
        want_nvram = nvram_chk.get_active()
        want_removable = removable_chk.get_active()
        dlg.destroy()
        if resp != Gtk.ResponseType.OK:
            return
        if not src_path or not esp_dev:
            self._message(self.cfg.get("efi_rebuild_title", ""),
                          self.cfg.get("efi_rebuild_need_fields", ""))
            return
        cmd = [os.path.join(self.lib_dir, "efi-rebuild.sh"), "rebuild",
               "--esp-dev", esp_dev, "--source", src_type,
               "--source-path", src_path, "--label", label]
        if root:
            cmd += ["--root", root]
        if not want_nvram:
            cmd.append("--no-nvram")
        if not want_removable:
            cmd.append("--no-removable")
        rc, out = run_cmd(cmd, env=self.esp_env())
        title = self.cfg.get("efi_rebuild_ok_title" if rc == 0
                             else "efi_rebuild_fail_title", "")
        self._message(title, out)
        self._load_left(self.left_mode)

    # ---------- exit ----------
    def _discard_staged(self):
        for script in ("efi-bootmgr.sh", "grub-menu.sh"):
            run_cmd([os.path.join(self.lib_dir, script), "discard"], env=self.esp_env())

    def _on_finish(self, _btn, code):
        if code == 1:
            self._discard_staged()
        self.rc = code
        Gtk.main_quit()

    def _on_close(self, _widget, _event):
        self._discard_staged()
        self.rc = 1
        Gtk.main_quit()
        return True

    def _on_key(self, _widget, event):
        if event.keyval == Gdk.KEY_Escape:
            self._discard_staged()
            self.rc = 1
            Gtk.main_quit()
            return True
        return False


def main():
    if len(sys.argv) < 2:
        sys.stderr.write("usage: gtk-panel.py <config>\n")
        return 1
    cfg = load_config(sys.argv[1])
    panel = BootRepairPanel(cfg)
    Gtk.main()
    if panel.rc == 11:
        sys.stdout.write("|".join(panel._field_values()) + "\n")
        sys.stdout.flush()
    return panel.rc


if __name__ == "__main__":
    sys.exit(main())
