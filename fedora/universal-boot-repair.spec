Name:           universal-boot-repair
Version:        0.2.0
Release:        1%{?dist}
Summary:        Universal GRUB boot repair helper with localized GUI

License:        GPL-3.0-or-later
URL:            https://github.com/mayloglog/universal-boot-repair
Source0:        %{name}-%{version}.tar.gz
BuildArch:      noarch

Requires:       bash
Requires:       util-linux
Requires:       parted
Requires:       os-prober
Requires:       grub2-tools
Requires:       python3-gobject
Requires:       gtk3
Recommends:     dosfstools
Recommends:     gdisk
Recommends:     grub2-efi-x64
Recommends:     shim-x64
Recommends:     grub2-pc

%description
Repair GRUB on another installed Linux system (Arch/Manjaro, Ubuntu/Debian,
Fedora/RHEL family). Lets the user pick EFI, root, /boot and /home partitions
in a localized GTK3 GUI or CLI, then reinstall GRUB, regenerate the
menu, or append a single boot entry. Refuses to modify the running system.

%prep
%setup -q

%build
# Pure shell scripts; nothing to compile.

%install
install -Dm755 boot-repair.sh %{buildroot}%{_bindir}/boot-repair
install -Dm644 boot-repair.desktop %{buildroot}%{_datadir}/applications/boot-repair.desktop
for f in lib/*.sh; do
    install -Dm755 "$f" "%{buildroot}%{_datadir}/boot-repair/lib/$(basename "$f")"
done
install -Dm755 lib/gtk-panel.py "%{buildroot}%{_datadir}/boot-repair/lib/gtk-panel.py"
install -Dm755 lib/gtk-dialogs.py "%{buildroot}%{_datadir}/boot-repair/lib/gtk-dialogs.py"
for f in lib/locale/*.sh; do
    install -Dm644 "$f" "%{buildroot}%{_datadir}/boot-repair/lib/locale/$(basename "$f")"
done
# All three adapters are installed so any host can repair any supported target.
for f in arch/arch-distro.sh debian/debian-distro.sh fedora/fedora-distro.sh; do
    install -Dm644 "$f" "%{buildroot}%{_datadir}/boot-repair/$f"
done
install -Dm644 README.md "%{buildroot}%{_docdir}/%{name}/README.md"
install -Dm644 docs/PITFALLS.zh-CN.md "%{buildroot}%{_docdir}/%{name}/PITFALLS.zh-CN.md"

%post
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database %{_datadir}/applications >/dev/null 2>&1 || :
fi

%files
%{_bindir}/boot-repair
%{_datadir}/applications/boot-repair.desktop
%{_datadir}/boot-repair/
%{_docdir}/%{name}/

%changelog
* Thu Dec 31 2026 mayloglog <maylog@qq.com> - 0.2.0-1
- Make UEFI entry deletion safe: back up and disable exact ESP boot files to a user-chosen directory outside the ESP, and keep protected files referenced by other NVRAM entries.
- Add "Rebuild EFI" from LiveCD/host EFI or ISO, with NVRAM entry creation and optional GRUB reinstall.
- Add a GRUB menu visibility switch, auto-select the real ESP, and prefer detected LiveCD/host EFI sources over ISOs.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-18
- Add "Backup GRUB/EFI" (save dialog) and "Restore GRUB/EFI" (open dialog + confirmation) buttons.
- Backups are portable .tar.gz archives with ESP EFI/ files, UEFI NVRAM snapshot and GRUB config files; restore saves current files as .ubr-bak and reapplies Boot####/BootOrder/Timeout with native efibootmgr.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-17
- Remove the risky "Overwrite repair" button from the GUI; keep "Add repair" only.
- Add a staged "Delete" button between "Default" and "Timeout" for UEFI/GRUB entries with a confirmation dialog; deletions require "Update GRUB/EFI", and Cancel restores them.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-16
- Add an EFI partition picker in the left header to manage/edit GRUB menus on another disk's ESP.
- Double-click a GRUB entry to inspect and edit its title, linux/initrd lines and extra statements.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-15
- Enable the up/down/default/timeout toolbar in the GRUB view: staged changes are applied to /etc/default/grub and grub.cfg via native update-grub/grub-mkconfig on commit.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-14
- Replace the yad paned form with a self-drawn GTK3 panel (PyGObject) and move the UEFI/GRUB switch into the left-pane header; keep the yad paned form as a fallback.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-13
- Add UEFI/GRUB left-pane view switch, staged EFI changes and "Update GRUB/EFI" commit button; compact and right-align bottom toolbar.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-12
- Add BOOTICE-style UEFI boot order toolbar (move/default/timeout/update-grub) and dock the list to the top of the left pane.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-11
- Dock a read-only BOOTICE-style EFI boot entry list in the left pane of the main window (yad --paned/--plug).

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-10
- Add read-only BOOTICE-style EFI boot entry inspector with localized details.

* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-9
- Add Fedora/RHEL adapter, .desktop launcher and pkexec XAUTHORITY fix.
