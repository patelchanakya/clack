#!/bin/sh
# Render every Cash Register asset and composite it into ClackKit's resources.
# Usage: assets-src/cash_register/build.sh [samples] [only,parts]
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
RAW=${CR_RAW:-/tmp/cr_raw}
FINAL=${CR_FINAL:-/tmp/cr_final}
mkdir -p "$RAW" "$FINAL"
/Applications/Blender.app/Contents/MacOS/Blender -b -P "$HERE/render_parts.py" -- "$RAW" "$FINAL" "${1:-160}" "${2:-}"
python3 "$ROOT/assets-src/composite.py" "$RAW" "$FINAL" 1.5 0.5
cp "$FINAL"/cr_*.png "$ROOT/Clack/ClackKit/Resources/"
