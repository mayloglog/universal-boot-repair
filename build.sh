#!/bin/bash
# One-command build for universal-boot-repair.
#
#   ./build.sh            # native package for the current host + portable .tar.zst bundle
#   ./build.sh --arch     # Arch/Manjaro .pkg.tar.zst (via makepkg)
#   ./build.sh --deb      # Debian/Ubuntu .deb (via dpkg-deb)
#   ./build.sh --rpm      # Fedora/RHEL .rpm (via rpmbuild)
#   ./build.sh --appimage # offline-usable .AppImage (requires appimagetool at build time)
#   ./build.sh --bundle   # portable .tar.zst source bundle + install.sh only
#   ./build.sh --all      # all native formats + portable bundle
#
# All distributable artifacts are written to dist/.
set -euo pipefail
cd "$(dirname "$0")"

PKG="universal-boot-repair"
VER="0.1.0"
REL="18"
DIST="dist"
mkdir -p "$DIST"

HOST="unknown"
if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    case "${ID:-}:${ID_LIKE:-}" in
        *arch*|*manjaro*)                  HOST="arch" ;;
        *debian*|*ubuntu*|*linuxmint*)     HOST="debian" ;;
        *fedora*|*rhel*|*centos*|*rocky*|*alma*) HOST="fedora" ;;
    esac
fi

MODE="auto"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)   MODE="arch" ;;
        --deb)    MODE="deb" ;;
        --rpm)    MODE="rpm" ;;
        --appimage) MODE="appimage" ;;
        --bundle) MODE="bundle" ;;
        --all)    MODE="all" ;;
        -h|--help)
            sed -n '2,12p' "$0"
            exit 0 ;;
        *) echo "[build] ERROR: unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

build_arch() {
    command -v makepkg >/dev/null || {
        echo "[build] ERROR: makepkg not found (install pacman on Arch/Manjaro)" >&2
        exit 1
    }
    echo "[build] building Arch package via makepkg (in arch/)..."
    (cd arch && makepkg -s --noconfirm -f)
    local f
    for f in arch/"${PKG}"-*.pkg.tar.zst; do
        [[ -f "$f" ]] || continue
        mv -f "$f" "$DIST/"
        echo "[build] created: $DIST/${f##*/}"
    done
}

build_deb() {
    ./debian/build-deb.sh
}

build_rpm() {
    ./fedora/build-rpm.sh
}

build_appimage() {
    # Default image is self-extracting and does not need appimagetool or fuse2.
    ./appimage/build-appimage.sh
}

build_bundle() {
    local out="$DIST/${PKG}-${VER}-${REL}-any.tar.zst"
    tar --zstd -cf "$out" \
        --exclude='./.git' \
        --exclude='./dist' \
        --exclude='./build' \
        --exclude='./arch/pkg' \
        --exclude='./arch/src' \
        --exclude='*.pkg.tar.zst' \
        --exclude='*.deb' \
        --exclude='*.rpm' \
        --exclude='*.AppImage' \
        --exclude='./appimage/appimagetool*' \
        .
    echo "[build] created: $out"
}

case "$MODE" in
    arch)   build_arch ;;
    deb)    build_deb ;;
    rpm)    build_rpm ;;
    bundle) build_bundle ;;
    appimage) build_appimage ;;
    all)    build_arch; build_deb; build_rpm; build_appimage; build_bundle ;;
    auto)
        case "$HOST" in
            arch)   build_arch; build_bundle ;;
            debian) build_deb; build_bundle ;;
            fedora) build_rpm; build_bundle ;;
            *)
                echo "[build] WARNING: unknown host distro ($HOST); building portable bundle only" >&2
                build_bundle ;;
        esac
        ;;
esac
