#!/bin/bash
# Builds build/Talon.app. Needs macOS 14 or later with Xcode or its command line tools.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Talon"
BUNDLE_ID="${BUNDLE_ID:-local.talon.app}"
VERSION="${VERSION:-0.1.0}"
# "-" signs for this Mac only, and macOS then asks for Accessibility again after each rebuild.
# Set SIGN_IDENTITY to a certificate name to keep the permission between rebuilds.
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

swift build -c release --product "$NAME"

APP="build/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/$NAME" "$APP/Contents/MacOS/$NAME"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleName</key><string>$NAME</string>
    <key>CFBundleExecutable</key><string>$NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>$NAME opens a new note in Notes and a new Claude session in Terminal.</string>
</dict>
</plist>
PLIST

codesign --force --sign "$SIGN_IDENTITY" "$APP"
echo "Built $APP"
