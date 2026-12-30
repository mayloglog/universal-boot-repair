#!/bin/bash
# Build a self-contained, offline-usable AppImage for universal-boot-repair.
#
# Usage: ./appimage/build-appimage.sh   (or: ./build.sh --appimage)
#        ./appimage/build-appimage.sh --standard   # standard AppImage (needs libfuse.so.2)
#        ./appimage/build-appimage.sh --keep-appdir
#
# By default a self-extracting single-file image is produced: it runs directly
# without libfuse.so.2, appimagetool or network access, which suits offline
# rescue environments. --standard builds a conventional AppImage via
# appimagetool (APPIMAGETOOL=/path/to/appimagetool) for hosts with fuse2.
# Both bundle all project scripts, locales, distro adapters, the desktop
# launcher and an icon. Native boot commands (efibootmgr, grub-install,
# grub-mkconfig, parted, lsblk/findmnt) are intentionally called from the host
# Linux system because they must act on its real disks and firmware.
set -euo pipefail
cd "$(dirname "$0")/.."

PKG="universal-boot-repair"
VER="0.1.0"
REL="18"
ARCH="${UBR_ARCH:-x86_64}"
DIST="dist"
STAGE_BASE="${TMPDIR:-/tmp}/universal-boot-repair-appimage"
APPDIR="$STAGE_BASE/${PKG}.AppDir"
OUT="$DIST/${PKG}-${VER}-${REL}-${ARCH}.AppImage"
KEEP_APPDIR=0
STANDARD=0

for arg in "$@"; do
    case "$arg" in
        --keep-appdir) KEEP_APPDIR=1 ;;
        --standard)    STANDARD=1 ;;
        -h|--help)     sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "[build-appimage] ERROR: unknown option: $arg" >&2; exit 1 ;;
    esac
done

find_appimagetool() {
    if [[ -n "${APPIMAGETOOL:-}" ]]; then
        [[ -x "$APPIMAGETOOL" ]] && { printf '%s' "$APPIMAGETOOL"; return 0; }
        echo "[build-appimage] ERROR: APPIMAGETOOL is not executable: $APPIMAGETOOL" >&2
        return 1
    fi
    local cand
    for cand in \
        ./appimagetool-"$ARCH".AppImage \
        ./appimage/appimagetool-"$ARCH".AppImage \
        /usr/bin/appimagetool /usr/local/bin/appimagetool
    do
        [[ -x "$cand" ]] && { printf '%s' "$cand"; return 0; }
    done
    command -v appimagetool 2>/dev/null || true
}

mkdir -p "$DIST"
rm -rf "$STAGE_BASE"
mkdir -p "$APPDIR/usr/bin" \
         "$APPDIR/usr/share/boot-repair/lib/locale" \
         "$APPDIR/usr/share/boot-repair/arch" \
         "$APPDIR/usr/share/boot-repair/debian" \
         "$APPDIR/usr/share/boot-repair/fedora" \
         "$APPDIR/usr/share/doc/$PKG" \
         "$APPDIR/usr/share/icons/hicolor/256x256/apps"

install -m755 boot-repair.sh "$APPDIR/usr/bin/boot-repair"
for f in lib/*.sh; do
    install -m755 "$f" "$APPDIR/usr/share/boot-repair/lib/$(basename "$f")"
done
install -m755 lib/gtk-panel.py "$APPDIR/usr/share/boot-repair/lib/gtk-panel.py"
install -m755 lib/gtk-dialogs.py "$APPDIR/usr/share/boot-repair/lib/gtk-dialogs.py"
for f in lib/locale/*.sh; do
    install -m644 "$f" "$APPDIR/usr/share/boot-repair/lib/locale/$(basename "$f")"
done
install -m644 arch/arch-distro.sh "$APPDIR/usr/share/boot-repair/arch/arch-distro.sh"
install -m644 debian/debian-distro.sh "$APPDIR/usr/share/boot-repair/debian/debian-distro.sh"
install -m644 fedora/fedora-distro.sh "$APPDIR/usr/share/boot-repair/fedora/fedora-distro.sh"
install -m644 README.md "$APPDIR/usr/share/doc/$PKG/README.md"
install -m644 docs/README.zh-CN.md "$APPDIR/usr/share/doc/$PKG/README.zh-CN.md"
install -m644 docs/USER-GUIDE.md "$APPDIR/usr/share/doc/$PKG/USER-GUIDE.md"
install -m644 docs/USER-GUIDE.zh-CN.md "$APPDIR/usr/share/doc/$PKG/USER-GUIDE.zh-CN.md"
install -m644 docs/PITFALLS.zh-CN.md "$APPDIR/usr/share/doc/$PKG/PITFALLS.zh-CN.md"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/bash
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export APPDIR="$HERE"
export UBR_LIB_DIR="$HERE/usr/share/boot-repair/lib"
export UBR_PLATFORM_DIR="$HERE/usr/share/boot-repair"
export UBR_APPIMAGE=1
exec "$HERE/usr/bin/boot-repair" "$@"
EOF
chmod 755 "$APPDIR/AppRun"

cat > "$APPDIR/${PKG}.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Version=1.0
Name=Boot Repair
Name[zh_CN]=启动修复器
Name[zh_TW]=開機修復器
GenericName=GRUB Boot Repair
GenericName[zh_CN]=GRUB 引导修复
GenericName[zh_TW]=GRUB 開機引導修復
Comment=Repair EFI/GRUB on the local system or a selected EFI partition
Comment[zh_CN]=修复本机或指定 EFI 分区的 EFI/GRUB
Comment[zh_TW]=修復本機或指定 EFI 分割區的 EFI/GRUB
Exec=AppRun
Icon=universal-boot-repair
Terminal=false
Categories=System;
Keywords=grub;boot;repair;efi;bios;linux;
StartupNotify=true
EOF
mkdir -p "$APPDIR/usr/share/applications"
cp "$APPDIR/${PKG}.desktop" "$APPDIR/usr/share/applications/${PKG}.desktop"

ICON="$APPDIR/usr/share/icons/hicolor/256x256/apps/universal-boot-repair.png"
if command -v python3 >/dev/null 2>&1; then
    # Generate a simple offline icon with the Python standard library only.
    python3 - "$ICON" <<'PY'
import struct, sys, zlib

W = H = 256
rows = []
cx, cy, r = 128, 128, 118
for y in range(H):
    row = bytearray([0])
    for x in range(W):
        dx, dy = x - cx, y - cy
        if dx * dx + dy * dy > r * r:
            row.extend((0, 0, 0, 0))
            continue
        # Blue disc with a white upward boot arrow + horizontal base bar.
        white = (62 <= x <= 194 and 176 <= y <= 192) or \
                (112 <= x <= 144 and 82 <= y <= 168) or \
                (abs(x - 128) + (y - 82) <= 34 and y <= 116)
        row.extend((255, 255, 255, 255) if white else (30, 96, 190, 255))
    rows.append(bytes(row))
raw = b"".join(rows)

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

png = b"\x89PNG\r\n\x1a\n"
png += chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(raw, 9))
png += chunk(b"IEND", b"")
with open(sys.argv[1], "wb") as f:
    f.write(png)
PY
else
    for cand in \
        /usr/share/icons/hicolor/256x256/apps/preferences-system.png \
        /usr/share/pixmaps/preferences-system.png
    do
        [[ -f "$cand" ]] && { cp "$cand" "$ICON"; break; }
    done
fi
[[ -f "$ICON" ]] || {
    echo "[build-appimage] ERROR: cannot create an icon (python3 or a system icon is required)" >&2
    exit 1
}
cp "$ICON" "$APPDIR/universal-boot-repair.png"
ln -sf "usr/share/icons/hicolor/256x256/apps/universal-boot-repair.png" "$APPDIR/.DirIcon"

echo "[build-appimage] staging AppDir: $APPDIR"
if (( STANDARD )); then
    TOOL="$(find_appimagetool || true)"
    if [[ -z "$TOOL" ]]; then
        cat >&2 <<EOF
[build-appimage] ERROR: appimagetool not found.
Place appimagetool-${ARCH}.AppImage in ./appimage/ (or set APPIMAGETOOL=/path/to/appimagetool).
EOF
        exit 1
    fi
    echo "[build-appimage] using appimagetool: $TOOL"
    export ARCH
    "$TOOL" "$APPDIR" "$OUT"
else
    PAYLOAD="$STAGE_BASE/payload.tar.gz"
    tar -czf "$PAYLOAD" -C "$APPDIR" .
    cat > "$OUT" <<'LAUNCHER'
#!/bin/bash
# Self-extracting, fuse-free launcher for universal-boot-repair.
set -e
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
LINE="$(grep -a -n -m1 '^UBR_PAYLOAD_BEGIN$' "$SELF" | cut -d: -f1)" || {
    echo "[boot-repair] ERROR: payload marker not found in $SELF" >&2
    exit 1
}
TMP="$(mktemp -d "${TMPDIR:-/tmp}/ubr-image.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
tail -n +"$((LINE + 1))" "$SELF" | tar -xzf - -C "$TMP"
set +e
"$TMP/AppRun" "$@"
RC=$?
exit "$RC"
UBR_PAYLOAD_BEGIN
LAUNCHER
    cat "$PAYLOAD" >> "$OUT"
    rm -f "$PAYLOAD"
    echo "[build-appimage] fuse-free self-extracting image (no libfuse.so.2 needed)"
fi
chmod 755 "$OUT"
echo "[build-appimage] created: $OUT"
if (( KEEP_APPDIR )); then
    echo "[build-appimage] AppDir kept at: $APPDIR"
else
    rm -rf "$STAGE_BASE"
fi
