#!/bin/bash
# Regenerates Resources/AppIcon.icns from the icon drawn in Sources/PerchSnapshots/AppIcon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/Perch.iconset
swift run PerchSnapshots --iconset build/Perch.iconset
iconutil -c icns build/Perch.iconset -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
