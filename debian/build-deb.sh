#!/bin/bash
# Build a distributable Debian/Ubuntu .deb package from this source checkout.
# Requires: dpkg-deb (and nothing else; no root privileges needed).
# Usage: ./debian/build-deb.sh   (or: ./build.sh --deb)
set -euo pipefail
cd "$(dirname "$0")/.."

PKG="universal-boot-repair"
VER="0.1.0"
REL="18"
# Stage on a native Linux filesystem: NTFS/FAT mounts ignore chmod, and
# dpkg-deb requires the DEBIAN directory to be exactly 0755.
STAGE_BASE="${TMPDIR:-/tmp}/universal-boot-repair-deb"
STAGE="${STAGE_BASE}/${PKG}_${VER}-${REL}_all"
OUT="dist/${PKG}_${VER}-${REL}_all.deb"

command -v dpkg-deb >/dev/null || {
    echo "[build-deb] ERROR: dpkg-deb not found (install dpkg on Debian/Ubuntu)" >&2
    exit 1
}
[[ -f debian/control ]] || { echo "[build-deb] ERROR: debian/control missing" >&2; exit 1; }

mkdir -p dist
rm -rf "$STAGE_BASE"
mkdir -p "$STAGE/DEBIAN" "$STAGE/usr/bin" "$STAGE/usr/share/applications" \
         "$STAGE/usr/share/boot-repair/lib/locale" \
         "$STAGE/usr/share/boot-repair/arch" "$STAGE/usr/share/boot-repair/debian" \
         "$STAGE/usr/share/boot-repair/fedora" "$STAGE/usr/share/doc/$PKG"

install -m644 debian/control "$STAGE/DEBIAN/control"
install -m755 debian/postinst "$STAGE/DEBIAN/postinst"
install -m755 boot-repair.sh "$STAGE/usr/bin/boot-repair"
install -m644 boot-repair.desktop "$STAGE/usr/share/applications/boot-repair.desktop"

for f in lib/*.sh; do
    install -m755 "$f" "$STAGE/usr/share/boot-repair/lib/$(basename "$f")"
done
install -m755 lib/gtk-panel.py "$STAGE/usr/share/boot-repair/lib/gtk-panel.py"
install -m755 lib/gtk-dialogs.py "$STAGE/usr/share/boot-repair/lib/gtk-dialogs.py"
for f in lib/locale/*.sh; do
    install -m644 "$f" "$STAGE/usr/share/boot-repair/lib/locale/$(basename "$f")"
done
# All adapters are installed so any host can repair any supported target.
install -m644 arch/arch-distro.sh "$STAGE/usr/share/boot-repair/arch/arch-distro.sh"
install -m644 debian/debian-distro.sh "$STAGE/usr/share/boot-repair/debian/debian-distro.sh"
install -m644 fedora/fedora-distro.sh "$STAGE/usr/share/boot-repair/fedora/fedora-distro.sh"
install -m644 README.md "$STAGE/usr/share/doc/$PKG/README.md"
install -m644 docs/PITFALLS.zh-CN.md "$STAGE/usr/share/doc/$PKG/PITFALLS.zh-CN.md"

# dpkg-deb requires DEBIAN to be exactly 0755; staging on NTFS/FAT may
# inherit 0777 from the parent directory, so normalize all directories.
find "$STAGE" -type d -exec chmod 755 {} +

dpkg-deb --root-owner-group --build "$STAGE" "$OUT"
echo "[build-deb] created: $OUT"
dpkg-deb --info "$OUT" | sed -n '1,12p'
