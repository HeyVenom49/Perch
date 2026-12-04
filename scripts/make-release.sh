#!/bin/bash
# Builds a signed Perch.app and zips it for a GitHub release: build/release/Perch-<version>.zip
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
./scripts/build-app.sh --no-install
mkdir -p build/release
ZIP="build/release/Perch-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent build/Perch.app "$ZIP"
(cd build/release && shasum -a 256 "Perch-$VERSION.zip" | tee "Perch-$VERSION.zip.sha256")   # name only, so `shasum -c` works where it's downloaded
echo "Release: $ZIP"
