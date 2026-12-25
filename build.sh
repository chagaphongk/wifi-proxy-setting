#!/bin/sh
set -e
cd "$(dirname "$0")"

APP="build/wifi-proxy-setting.app"
CONTENTS="$APP/Contents"

rm -rf build
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"

swiftc -O -swift-version 5 -target arm64-apple-macos12.0 Sources/*.swift -o "$CONTENTS/MacOS/wifi-proxy-setting"
cp Resources/Info.plist "$CONTENTS/Info.plist"
cp Resources/proxy.sh "$CONTENTS/Resources/proxy.sh"
codesign --force --sign - "$APP"
echo "built: $PWD/$APP"
