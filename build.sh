#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=".build/Atoll Roco Egg.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Panel.html "$app/Contents/Resources/"
bin="$app/Contents/MacOS/AtollRocoEgg"
if [[ "$#" == 0 ]]; then
    /usr/bin/xcrun swiftc -swift-version 5 -O -target "$(uname -m)-apple-macosx14.6" Sources/*.swift -o "$bin"
elif [[ "$1" == --universal ]]; then
    for arch in arm64 x86_64; do
        /usr/bin/xcrun swiftc -swift-version 5 -O -target "$arch-apple-macosx14.6" Sources/*.swift -o ".build/$arch"
    done
    /usr/bin/xcrun lipo -create .build/arm64 .build/x86_64 -output "$bin"
else
    echo "用法：bash build.sh [--universal]" >&2
    exit 1
fi
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict "$app"
if [[ "$#" != 0 ]]; then
    /usr/bin/ditto -c -k --norsrc --keepParent "$app" .build/AtollRocoEgg.zip
    /usr/bin/shasum -a 256 .build/AtollRocoEgg.zip
fi
