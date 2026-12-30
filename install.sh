#!/bin/bash
# Generic installer for the portable .tar.zst source bundle.
# Automatically installs runtime dependencies via the host package manager,
# then installs boot-repair into /usr/bin and /usr/share/boot-repair.
# Usage (after extracting universal-boot-repair-*-src.tar.zst):
#   ./install.sh
set -euo pipefail
cd "$(dirname "$0")"

if (( EUID != 0 )); then
    if command -v sudo >/dev/null 2>&1; then
        exec sudo "$0" "$@"
    fi
    echo "[install] ERROR: root privileges required (run with sudo)" >&2
    exit 1
fi

PREFIX="${PREFIX:-/usr}"
DATADIR="$PREFIX/share/boot-repair"
LIBDIR="$DATADIR/lib"
DOCDIR="$PREFIX/share/doc/universal-boot-repair"
APPDIR="$PREFIX/share/applications"

install_deps() {
    if command -v pacman >/dev/null 2>&1; then
        echo "[install] installing Arch dependencies..."
        pacman -S --needed --noconfirm bash util-linux parted os-prober grub python-gobject gtk3
    elif command -v apt-get >/dev/null 2>&1; then
        echo "[install] installing Debian/Ubuntu dependencies..."
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
            bash util-linux parted os-prober grub-common grub2-common \
            python3-gi gir1.2-gtk-3.0
    elif command -v dnf >/dev/null 2>&1; then
        echo "[install] installing Fedora/RHEL dependencies..."
        dnf install -y bash util-linux parted os-prober \
            grub2-tools grub2-efi-x64 shim-x64 grub2-pc python3-gobject gtk3
    else
        echo "[install] WARNING: no supported package manager found; install python3-gi/GTK3, os-prober, parted and grub manually" >&2
    fi
}

install_deps
install -Dm755 boot-repair.sh "$PREFIX/bin/boot-repair"
install -Dm644 boot-repair.desktop "$APPDIR/boot-repair.desktop"
for f in lib/*.sh; do
    install -Dm755 "$f" "$LIBDIR/$(basename "$f")"
done
install -Dm755 lib/gtk-panel.py "$LIBDIR/gtk-panel.py"
install -Dm755 lib/gtk-dialogs.py "$LIBDIR/gtk-dialogs.py"
for f in lib/locale/*.sh; do
    install -Dm644 "$f" "$LIBDIR/locale/$(basename "$f")"
done
install -Dm644 arch/arch-distro.sh "$DATADIR/arch/arch-distro.sh"
install -Dm644 debian/debian-distro.sh "$DATADIR/debian/debian-distro.sh"
install -Dm644 fedora/fedora-distro.sh "$DATADIR/fedora/fedora-distro.sh"
install -Dm644 README.md "$DOCDIR/README.md"
[[ -f docs/PITFALLS.zh-CN.md ]] && install -Dm644 docs/PITFALLS.zh-CN.md "$DOCDIR/PITFALLS.zh-CN.md"
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPDIR" >/dev/null 2>&1 || true
fi
echo "[install] done: $PREFIX/bin/boot-repair"
