#!/bin/zsh
# Baut ScheinAus.app neben diesem Skript.
set -euo pipefail
cd "${0:A:h}"

APP=ScheinAus.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

xcrun swiftc -O -module-cache-path "${TMPDIR:-/tmp}/scheinaus-mc" \
  -target arm64-apple-macos13 main.swift -o "$APP/Contents/MacOS/ScheinAus"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>ScheinAus</string>
  <key>CFBundleIdentifier</key><string>local.scheinaus</string>
  <key>CFBundleExecutable</key><string>ScheinAus</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Zum Stummschalten des Tons.</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>local.scheinaus</string>
      <key>CFBundleURLSchemes</key><array><string>scheinaus</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Fertig: $(pwd)/$APP"
