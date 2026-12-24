#!/bin/sh
set -e
cd "$(dirname "$0")"
swift build -c release
APP=BountyHunterClipboard.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/BountyHunterClipboard" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
codesign --force -s - "$APP"
echo "Built $APP"
