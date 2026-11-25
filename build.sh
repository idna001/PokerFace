#!/bin/zsh
# Builds PokerFace.app next to this script.
set -euo pipefail
cd "${0:A:h}"

APP=PokerFace.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

xcrun swiftc -O -module-cache-path "${TMPDIR:-/tmp}/pokerface-mc" \
  -target arm64-apple-macos13 main.swift -o "$APP/Contents/MacOS/PokerFace"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>PokerFace</string>
  <key>CFBundleIdentifier</key><string>io.github.idna001.pokerface</string>
  <key>CFBundleExecutable</key><string>PokerFace</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1.0</string>
  <key>CFBundleVersion</key><string>2</string>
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
