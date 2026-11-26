#!/bin/bash
# Builds MouseFix.app (works with just the Xcode Command Line Tools).
#
#   ./build.sh            -> release build in ./build/MouseFix.app
#   ./build.sh debug      -> debug build
#   ./build.sh install    -> release build, copied to /Applications
#
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MouseFix"
BUNDLE_ID="local.mousefix.app"
VERSION="1.0.0"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"

CONFIG="release"
INSTALL=0
case "${1:-}" in
    debug) CONFIG="debug" ;;
    install) INSTALL=1 ;;
esac

echo "▸ Compiling ($CONFIG)…"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_DIR/MouseFix" "$APP/Contents/MacOS/$APP_NAME"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

echo "▸ Rendering icon…"
ICONSET="build/AppIcon.iconset"
if [ ! -f build/AppIcon.icns ] || [ Scripts/make_icon.swift -nt build/AppIcon.icns ]; then
    rm -rf "$ICONSET"
    swift Scripts/make_icon.swift "$ICONSET" >/dev/null
    iconutil -c icns "$ICONSET" -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 MrSpock222. Based on Mac Mouse Fix by Noah Nuebling (MMF License).</string>
</dict>
</plist>
PLIST

echo "▸ Signing (ad-hoc)…"
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP"

echo "✓ Built $APP"

if [ "$INSTALL" = 1 ]; then
    echo "▸ Installing to /Applications…"
    pkill -x "$APP_NAME" 2>/dev/null || true
    rm -rf "/Applications/$APP_NAME.app"
    cp -R "$APP" "/Applications/"
    echo "✓ Installed /Applications/$APP_NAME.app"
fi
