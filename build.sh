#!/bin/zsh
# Builds PokerFace.app (including its icon) next to this script.
set -euo pipefail
cd "${0:A:h}"

VERSION=1.5.0
BUILD_NUMBER=7

APP=PokerFace.app
BUILD=build
MODULE_CACHE="${TMPDIR:-/tmp}/pokerface-mc"

rm -rf "$APP" "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD"

# App icon: drawn by tools/make-icon.swift, packed with iconutil.
xcrun swiftc -O -module-cache-path "$MODULE_CACHE" tools/make-icon.swift -o "$BUILD/make-icon"
"$BUILD/make-icon" "$BUILD/AppIcon.iconset" "$BUILD/icon-1024.png"
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

# The app itself.
xcrun swiftc -O -module-cache-path "$MODULE_CACHE" \
  -target arm64-apple-macos13 main.swift Updater.swift ${=SWIFT_FLAGS:-} -o "$APP/Contents/MacOS/PokerFace"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>PokerFace</string>
  <key>CFBundleIdentifier</key><string>io.github.idna001.pokerface</string>
  <key>CFBundleExecutable</key><string>PokerFace</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>PokerFace mutes the sound while your Mac pretends to be off.</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>io.github.idna001.pokerface</string>
      <key>CFBundleURLSchemes</key><array><string>pokerface</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Done: $(pwd)/$APP"
