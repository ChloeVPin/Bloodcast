#!/bin/sh
# Build Bloodcast and wrap it in dist/Bloodcast.app.
#
# It is signed ad hoc unless BLOODCAST_SIGN_ID names a signing identity. macOS ties the Accessibility
# permission to the signature, so an ad hoc build has to be allowed again after every rebuild.
set -eu
cd "$(dirname "$0")/.."
blood build
APP=dist/Bloodcast.app
VERSION=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' package.blood)
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp bloodcast "$APP/Contents/MacOS/bloodcast"
cp assets/Bloodcast.icns "$APP/Contents/Resources/Bloodcast.icns"
cp LICENSE THIRD_PARTY.md "$APP/Contents/Resources/"
cp -R licenses "$APP/Contents/Resources/"
# The layered icon, for macOS 26 and later. Older systems use the .icns.
rm -f "$APP/Contents/Resources/Assets.car"
ICON_NAME=
if [ -f assets/Assets.car ]; then
    cp assets/Assets.car "$APP/Contents/Resources/Assets.car"
    ICON_NAME='<key>CFBundleIconName</key><string>AppIcon</string>'
fi
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>bloodcast</string>
    <key>CFBundleIconFile</key><string>Bloodcast</string>
    $ICON_NAME
    <key>CFBundleIdentifier</key><string>io.github.chloevpin.bloodcast</string>
    <key>CFBundleName</key><string>Bloodcast</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSUIElement</key><true/>
    <key>NSAppleEventsUsageDescription</key><string>Bloodcast uses this for dark mode, Empty Trash, log out, restart and shut down.</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
# The hardened runtime keeps other programs from loading code into Bloodcast, which may hold the
# Accessibility permission. The entitlement lets system actions such as dark mode still ask to
# control System Events and Finder.
codesign --force --options runtime --entitlements scripts/bloodcast.entitlements --sign "${BLOODCAST_SIGN_ID:--}" "$APP"
echo "built $APP $VERSION"
