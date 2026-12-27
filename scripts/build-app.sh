#!/bin/sh
# Builds a release Earshot.app into build/.
#   scripts/build-app.sh            ad-hoc signed, for this Mac
#   SIGN_ID="certificate name" scripts/build-app.sh
set -eu
cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-1}"
APP=build/Earshot.app

swift build -c release --arch arm64 --scratch-path .build/app
BIN="$(swift build -c release --arch arm64 --scratch-path .build/app --show-bin-path)/Earshot"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Earshot"
strip -x "$APP/Contents/MacOS/Earshot"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.apurvamukherjee.earshot</string>
    <key>CFBundleName</key><string>Earshot</string>
    <key>CFBundleDisplayName</key><string>Earshot</string>
    <key>CFBundleExecutable</key><string>Earshot</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>LSMinimumSystemVersion</key><string>14.2</string>
    <key>LSUIElement</key><true/>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSAudioCaptureUsageDescription</key><string>Earshot plays each app's sound from where its window is. Nothing is recorded, saved or sent.</string>
    <key>NSHumanReadableCopyright</key><string>Copyright © 2026 Apurva Mukherjee</string>
</dict>
</plist>
PLIST

codesign --force --options runtime --timestamp=none --sign "${SIGN_ID:--}" "$APP"
echo "built $APP ($(du -sh "$APP" | cut -f1))"
