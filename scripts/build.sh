#!/bin/bash
# Builds build/Sahi.app: SwiftPM release build, bundle assembly, code signing.
# Usage: scripts/build.sh            (signs with the first Apple Development identity)
#        SAHI_IDENTITY=<sha or name> scripts/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SAHI_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')}"
if [ -z "$IDENTITY" ]; then
  echo "No signing identity found. Set SAHI_IDENTITY to a certificate from your keychain." >&2
  exit 1
fi

# Notarization needs a secure timestamp; local builds skip it so they work offline.
TIMESTAMP="--timestamp=none"
case "$IDENTITY" in "Developer ID"*) TIMESTAMP="--timestamp" ;; esac

swift build -c release
BIN="$(swift build -c release --show-bin-path)"

APP="build/Sahi.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp -R Resources/en.lproj Resources/ar.lproj Resources/AppIcon.icns "$APP/Contents/Resources/"
cp "$BIN/Sahi" "$APP/Contents/MacOS/"
mkdir -p "$APP/Contents/Frameworks"
cp -R "$BIN/Sparkle.framework" "$APP/Contents/Frameworks/"

# Inside out: Sparkle's own tools, the framework, then the app.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --options runtime $TIMESTAMP --sign "$IDENTITY" "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
codesign --force --options runtime $TIMESTAMP --preserve-metadata=entitlements \
  --sign "$IDENTITY" "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
codesign --force --options runtime $TIMESTAMP --sign "$IDENTITY" "$SPARKLE/Versions/B/Autoupdate"
codesign --force --options runtime $TIMESTAMP --sign "$IDENTITY" "$SPARKLE/Versions/B/Updater.app"
codesign --force --options runtime $TIMESTAMP --sign "$IDENTITY" "$SPARKLE"
codesign --force --options runtime $TIMESTAMP --entitlements Resources/Sahi.entitlements \
  --sign "$IDENTITY" "$APP"
codesign --verify --strict --deep "$APP"

echo "Built $APP"
