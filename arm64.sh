set -euo pipefail
if [[ "$(/usr/sbin/sysctl -n hw.optional.arm64)" != 1 ]]; then
    echo "这两个安装包需要 Apple 芯片。" >&2
    exit 1
fi
if ! /usr/bin/sw_vers -productVersion | /usr/bin/awk -F. '{exit !($1 > 14 || ($1 == 14 && $2 >= 6))}'; then
    echo "需要 macOS 14.6 或更新版本。" >&2
    exit 1
fi
check_archive() {
    local expected actual
    expected=$(cat "$2")
    actual=$(/usr/bin/shasum -a 256 "$1" | /usr/bin/awk '{print $1}')
    if [[ -z "$expected" || "$actual" != "$expected" ]]; then
        echo "安装包校验失败 $1" >&2
        return 1
    fi
}
check_bundle() {
    /usr/bin/codesign --verify --strict "$1"
    [[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist")" == "$2" ]]
    [[ "$(/usr/bin/plutil -extract CFBundleExecutable raw "$1/Contents/Info.plist")" == "$3" ]]
    if [[ "$(/usr/bin/file -b "$1/Contents/MacOS/$3")" != "Mach-O 64-bit executable arm64"* ]]; then
        echo "应用架构与 arm64 安装包不符。" >&2
        return 1
    fi
    echo "$3 · arm64 · 签名校验通过"
}
