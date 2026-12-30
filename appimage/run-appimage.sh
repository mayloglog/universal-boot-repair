#!/bin/bash
# Launch the built AppImage even on hosts without libfuse.so.2 (fuse2).
# Usage: ./appimage/run-appimage.sh [path/to/*.AppImage] [args...]
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="${1:-}"
if [[ -z "$IMAGE" || ! -f "$IMAGE" ]]; then
    IMAGE="$(ls -1 dist/universal-boot-repair-*-x86_64.AppImage 2>/dev/null | head -1 || true)"
    if [[ -z "$IMAGE" ]]; then
        echo "[run-appimage] ERROR: AppImage not found. Pass its path or build with ./build.sh --appimage." >&2
        exit 1
    fi
else
    shift
fi

chmod +x "$IMAGE"
if ! ldconfig -p 2>/dev/null | grep -q 'libfuse\.so\.2'; then
    export APPIMAGE_EXTRACT_AND_RUN=1
fi
exec "$IMAGE" "$@"
