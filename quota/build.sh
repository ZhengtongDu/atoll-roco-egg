#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v rsvg-convert >/dev/null; then
    echo "从源码构建需要 librsvg 提供的 rsvg-convert。" >&2
    exit 1
fi
mkdir -p .build
stage=$(mktemp -d .build/package.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/AtollQuota.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Icons/LICENSE "$app/Contents/Resources/LobeHub-LICENSE.txt"
for icon in codex antigravity; do
    rsvg-convert --format=pdf -w 96 -h 96 --stylesheet=Icons/monochrome.css \
        "Icons/$icon.svg" -o "$app/Contents/Resources/$icon.pdf"
done
bin="$app/Contents/MacOS/AtollQuota"
/usr/bin/xcrun swiftc -swift-version 5 -Osize -whole-module-optimization \
    -target arm64-apple-macosx14.6 Sources/*.swift -o "$bin"
[[ "$(/usr/bin/xcrun lipo -archs "$bin")" == arm64 ]]
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict "$app"
/usr/bin/ditto -c -k --norsrc --keepParent "$app" "$stage/AtollQuota-arm64.zip"
mv "$stage/AtollQuota-arm64.zip" .build/
/usr/bin/shasum -a 256 .build/AtollQuota-arm64.zip
