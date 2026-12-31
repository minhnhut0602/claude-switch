#!/bin/sh
# Assembles the menu-bar app bundle.
# Usage: make-app.sh <binary> <dest.app> <version> [icon.icns]
set -eu
binary=$1 app=$2 version=$3 icon=${4:-}

case $version in
  ''|*[!0-9.]*) echo "invalid version \"$version\": use numbers and dots, like 1.2.0" >&2; exit 1 ;;
esac

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/claude-switch-bar"
chmod +x "$app/Contents/MacOS/claude-switch-bar"
if [ -n "$icon" ]; then cp "$icon" "$app/Contents/Resources/AppIcon.icns"; fi

cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Claude Switch Bar</string>
    <key>CFBundleDisplayName</key>
    <string>Claude Switch Bar</string>
    <key>CFBundleIdentifier</key>
    <string>com.claudeswitch.bar</string>
    <key>CFBundleExecutable</key>
    <string>claude-switch-bar</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$version</string>
    <key>CFBundleVersion</key>
    <string>$version</string>
    <key>LSMinimumSystemVersion</key>
    <string>12.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF
plutil -lint -s "$app/Contents/Info.plist"
