#!/bin/bash
# Builds Perch.app with Command Line Tools only, signs it, installs to ~/Applications and launches it.
set -euo pipefail
cd "$(dirname "$0")/.."
IDENTITY="Perch Local Signing"
APP="build/Perch.app"
DEST="$HOME/Applications/Perch.app"

swift build -c release --product Perch
BIN="$(swift build -c release --show-bin-path)/Perch"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Perch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/BraveExtension "$APP/Contents/Resources/BraveExtension"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
[ -f Resources/Perch.entitlements ] && ENT=(--entitlements Resources/Perch.entitlements) || ENT=()

if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
  codesign --force --options runtime --timestamp=none ${ENT[@]+"${ENT[@]}"} --sign "$IDENTITY" "$APP"
else
  echo "!!! WARNING: signing identity '$IDENTITY' not found — signing ad-hoc."
  echo "!!! macOS permissions will reset on every rebuild. Run scripts/make-signing-cert.sh once."
  codesign --force --options runtime ${ENT[@]+"${ENT[@]}"} --sign - "$APP"
fi

pkill -x Perch || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$APP" "$DEST"
open "$DEST"
echo "Installed $DEST"
