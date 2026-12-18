#!/usr/bin/env bash
# Build Contour.app (universal) and a .dmg into ./dist. Run on macOS with Xcode or the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=Echolock
VERSION="${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/$APP"

rm -rf dist && mkdir -p "dist/$APP.app/Contents/MacOS" "dist/$APP.app/Contents/Resources"
cp "$BIN" "dist/$APP.app/Contents/MacOS/$APP"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "dist/$APP.app/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "dist/$APP.app/Contents/Resources/" || true

# Ad-hoc signature, so macOS can track the microphone permission. Set SIGN_ID to sign with a Developer ID.
codesign --force --deep --options runtime --entitlements Resources/Echolock.entitlements --sign "${SIGN_ID:--}" "dist/$APP.app"

hdiutil create -volname "$APP" -srcfolder "dist/$APP.app" -ov -format UDZO "dist/$APP-$VERSION.dmg" >/dev/null
echo "Built dist/$APP.app and dist/$APP-$VERSION.dmg"
