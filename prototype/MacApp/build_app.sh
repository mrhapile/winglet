#!/bin/bash
set -eu
cd "$(dirname "$0")"
swift build -c release
app="$PWD/Winglet.app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/WingletApp" "$app/Contents/MacOS/WingletApp"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
<key>CFBundleIdentifier</key><string>com.mrhapile.winglet</string>
<key>CFBundleExecutable</key><string>WingletApp</string>
<key>CFBundleName</key><string>Winglet</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
