#!/bin/bash
# Builds Perch.app with Command Line Tools only, signs it, installs it into /Applications and opens it.
# (Falls back to ~/Applications when /Applications isn't writable, e.g. a non-admin account.)
# --no-install: only build and sign build/Perch.app (used by make-release.sh).
set -euo pipefail
INSTALL=1; [ "${1:-}" = "--no-install" ] && INSTALL=0
cd "$(dirname "$0")/.."
IDENTITY="Perch Local Signing"
APP="build/Perch.app"
DEST="/Applications/Perch.app"
[ -w /Applications ] || DEST="$HOME/Applications/Perch.app"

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

if [ "$INSTALL" = 0 ]; then echo "Built $APP"; exit 0; fi

pkill -x Perch || true
mkdir -p "$(dirname "$DEST")"
rm -rf "$DEST"
ditto "$APP" "$DEST"
open "$DEST"
# An older build in ~/Applications would show up twice in Spotlight; keep only the one just installed.
[ "$DEST" != "$HOME/Applications/Perch.app" ] && rm -rf "$HOME/Applications/Perch.app"
echo
echo "✅ Perch is installed: $DEST (it's opening now)"
