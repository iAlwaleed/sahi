#!/bin/bash
# Makes a public release: signed and notarized DMG plus the update feed Sparkle reads.
#
# One-time setup:
#   1. A "Developer ID Application" certificate in the keychain.
#   2. Notary login, one of:
#        an App Store Connect API key in ASC_PRIVATE_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID, or
#        xcrun notarytool store-credentials sahi-notary   (Apple ID, team, app-specific password)
#   3. The update signing key is already in the login keychain (account io.github.ialwaleed.sahi).
#      Back it up: .build/artifacts/sparkle/Sparkle/bin/generate_keys --account io.github.ialwaleed.sahi -x key.txt
#
# Each release:
#   1. Raise CFBundleShortVersionString AND CFBundleVersion in Resources/Info.plist.
#   2. SAHI_IDENTITY="Developer ID Application: ..." scripts/release.sh
#      The script publishes a GitHub release with the DMG and appcast.xml. Installed copies read
#      releases/latest/download/appcast.xml, so they see it on their next check.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${SAHI_IDENTITY:?Set SAHI_IDENTITY to your Developer ID Application identity}"
PROFILE="${SAHI_NOTARY_PROFILE:-sahi-notary}"
REPO="${SAHI_REPO:-iAlwaleed/sahi}"
TOOLS=".build/artifacts/sparkle/Sparkle/bin"

scripts/build.sh
scripts/make_dmg.sh
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' build/Sahi.app/Contents/Info.plist)"
DMG="build/Sahi-$VERSION.dmg"

codesign --force --timestamp --sign "$SAHI_IDENTITY" "$DMG"
if [ -n "${ASC_PRIVATE_KEY_PATH:-}" ] && [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ]; then
  xcrun notarytool submit "$DMG" --key "$ASC_PRIVATE_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait
else
  xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
fi
xcrun stapler staple "$DMG"

# The feed lists only the newest version: Sparkle needs nothing more for full updates.
rm -rf build/updates
mkdir -p build/updates
cp "$DMG" build/updates/
"$TOOLS/generate_appcast" --account io.github.ialwaleed.sahi \
  --download-url-prefix "https://github.com/$REPO/releases/download/v$VERSION/" build/updates

gh release create "v$VERSION" "$DMG" build/updates/appcast.xml \
  --repo "$REPO" --title "Sahi $VERSION" --notes "Improvements and fixes."
echo "Released Sahi $VERSION"
