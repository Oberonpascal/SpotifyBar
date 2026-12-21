#!/bin/bash
set -e
cd "$(dirname "$0")"
APP=SpotifyBar.app
mkdir -p "$APP/Contents/MacOS"
swiftc -O main.swift -o "$APP/Contents/MacOS/SpotifyBar"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>SpotifyBar</string>
  <key>CFBundleIdentifier</key><string>local.spotifybar</string>
  <key>CFBundleName</key><string>SpotifyBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Нужно, чтобы управлять Spotify.</string>
</dict></plist>
EOF
codesign --force --sign - "$APP"
echo "Готово: $APP"
open "$APP"
