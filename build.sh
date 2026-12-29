#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=".build/Atoll Roco Egg.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Panel.html "$app/Contents/Resources/"
bin="$app/Contents/MacOS/AtollRocoEgg"
if [[ "$#" != 0 && "$*" != --arm64 ]]; then
    echo "用法 bash build.sh [--arm64]" >&2
    exit 1
fi
/usr/bin/xcrun swiftc -swift-version 5 -O -target arm64-apple-macosx14.6 Sources/*.swift -o "$bin"
[[ "$(/usr/bin/xcrun lipo -archs "$bin")" == arm64 ]]
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict "$app"
if [[ "$#" != 0 ]]; then
    /usr/bin/ditto -c -k --norsrc --keepParent "$app" .build/AtollRocoEgg-arm64.zip
    /usr/bin/shasum -a 256 .build/AtollRocoEgg-arm64.zip
fi
