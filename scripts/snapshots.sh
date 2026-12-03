#!/bin/bash
# Renders every PerchUI screen/state to build/snapshots (PNG + gallery.html).
# With --show DIR, also copies them into DIR (e.g. the review companion's content folder).
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=build/snapshots
rm -rf "$OUT"
swift run PerchSnapshots "$OUT"
if [ "${1:-}" = "--show" ] && [ -n "${2:-}" ]; then
  cp "$OUT"/*.png "$2"/
  cp "$OUT/gallery.html" "$2/gallery-$(date +%H%M%S).html"
fi
