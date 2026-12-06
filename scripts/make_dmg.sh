#!/bin/bash
# Builds build/Sahi-<version>.dmg from build/Sahi.app.
# For a public release, build with a Developer ID identity first and notarize the DMG:
#   SAHI_IDENTITY="Developer ID Application: ..." scripts/build.sh
#   scripts/make_dmg.sh
#   xcrun notarytool submit build/Sahi-<version>.dmg --keychain-profile <profile> --wait
#   xcrun stapler staple build/Sahi-<version>.dmg
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Sahi.app"
[ -d "$APP" ] || { echo "Run scripts/build.sh first." >&2; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="build/Sahi-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "${STAGE:?}"' EXIT

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Sahi" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "Built $DMG"
