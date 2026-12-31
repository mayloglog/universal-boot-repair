#!/bin/bash
# Build a Fedora/RHEL noarch RPM from this source checkout.
#
#   ./fedora/build-rpm.sh     # or: ../build.sh --rpm
#
# Requires rpmbuild (sudo dnf install -y rpm-build). Builds in a temporary
# directory under /tmp so NTFS/FUSE mounts cannot break RPM file permissions.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PKG="universal-boot-repair"
VER="0.2.0"
DIST="$ROOT/dist"
mkdir -p "$DIST"

command -v rpmbuild >/dev/null || {
    echo "[build-rpm] ERROR: rpmbuild not found; install with: sudo dnf install -y rpm-build" >&2
    exit 1
}

WORK="$(mktemp -d /tmp/ubr-rpm-XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}

# %setup -q expects the tarball to contain a single top-level directory named
# %{name}-%{version}. Stage the sources under that name first; packing "." with
# no top-level directory makes %prep fail with "cd: ... No such file or directory".
STAGE="$WORK/BUILD/${PKG}-${VER}"
mkdir -p "$STAGE"
tar -cf - \
    --exclude='./.git' \
    --exclude='./dist' \
    --exclude='./build' \
    --exclude='./arch/pkg' \
    --exclude='./arch/src' \
    --exclude='*.rpm' \
    --exclude='*.deb' \
    --exclude='*.pkg.tar.zst' \
    --exclude='*.tar.zst' \
    . | tar -xf - -C "$STAGE"
tar -czf "$WORK/SOURCES/${PKG}-${VER}.tar.gz" -C "$WORK/BUILD" "${PKG}-${VER}"
cp fedora/universal-boot-repair.spec "$WORK/SPECS/"

rpmbuild --define "_topdir $WORK" -bb "$WORK/SPECS/${PKG}.spec"

found=0
for f in "$WORK"/RPMS/noarch/*.rpm; do
    [[ -f "$f" ]] || continue
    cp -f "$f" "$DIST/"
    echo "[build-rpm] created: $DIST/${f##*/}"
    found=1
done
(( found )) || { echo "[build-rpm] ERROR: no RPM produced" >&2; exit 1; }
