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
codesign --force -s - "$APP"
echo "Built $APP"
