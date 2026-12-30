Name:           universal-boot-repair
Version:        0.1.0
Release:        9%{?dist}
Summary:        Universal GRUB boot repair helper with localized GUI

License:        GPL-3.0-or-later
URL:            https://github.com/mayloglog/universal-boot-repair
Source0:        %{name}-%{version}.tar.gz
BuildArch:      noarch

Requires:       bash
Requires:       util-linux
Requires:       parted
Requires:       yad
Requires:       os-prober
Requires:       grub2-tools
Recommends:     zenity
Recommends:     dosfstools
Recommends:     gdisk
Recommends:     grub2-efi-x64
Recommends:     shim-x64
Recommends:     grub2-pc

%description
Repair GRUB on another installed Linux system (Arch/Manjaro, Ubuntu/Debian,
Fedora/RHEL family). Lets the user pick EFI, root, /boot and /home partitions
in a localized GUI (yad/zenity) or CLI, then reinstall GRUB, regenerate the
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
* Wed Dec 30 2026 mayloglog <maylog@qq.com> - 0.1.0-9
- Add Fedora/RHEL adapter, .desktop launcher and pkexec XAUTHORITY fix.
