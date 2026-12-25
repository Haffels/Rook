#!/bin/sh
set -e
cd "$(dirname "$0")"
swift build -c release
APP=Rook.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Rook" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources" .build/AppIcon.iconset
for s in 16 32 128 256 512; do
    sips -z $s $s icon.png --out .build/AppIcon.iconset/icon_${s}x$s.png >/dev/null
    sips -z $((s*2)) $((s*2)) icon.png --out .build/AppIcon.iconset/icon_${s}x$s@2x.png >/dev/null
done
iconutil -c icns .build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
# Use your own certificate if you have one, so Keychain remembers the app.
ID=-
security find-identity -p codesigning | grep -q "Rook Signing" && ID="Rook Signing"
codesign --force -s "$ID" "$APP"
echo "Built $APP"
