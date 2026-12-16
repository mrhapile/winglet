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
identity="Winglet Dev"
fingerprint=$(security find-identity -v -p codesigning | awk -F'"' -v name="$identity" '$2 == name {split($1, fields, " "); print fields[2]}')
if ! [[ "$fingerprint" =~ ^[A-Fa-f0-9]{40}$ ]]; then
    echo "Expected exactly one valid Winglet Dev signing identity" >&2
    exit 1
fi
# Pin the signing certificate, so changes to the executable do not change the requirement.
codesign --force --sign "$fingerprint" \
    -r="designated => identifier \"com.mrhapile.winglet\" and certificate leaf = H\"$fingerprint\"" "$app"
codesign --verify --strict "$app"
codesign -d -r- "$app"
