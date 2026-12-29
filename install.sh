#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
source ./arm64.sh
if ! /usr/bin/open -g -b com.Ebullioscopic.Atoll; then
    echo "请先安装并启动 Atoll，然后重试。" >&2
    exit 1
fi
mkdir -p "$support" "$HOME/Library/LaunchAgents"
stage=$(mktemp -d "$support/install.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
if [[ "$#" == 0 ]] && /usr/bin/xcode-select -p >/dev/null 2>&1 && /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
    /bin/bash build.sh
    /usr/bin/ditto ".build/Atoll Roco Egg.app" "$stage/Atoll Roco Egg.app"
elif [[ "$#" == 0 || "$1" == --release ]]; then
    archive=packages/AtollRocoEgg-arm64.zip
    check_archive "$archive" release.sha256
    /usr/bin/ditto -x -k "$archive" "$stage"
else
    echo "用法：bash install.sh [--release]" >&2
    exit 1
fi
check_bundle "$stage/Atoll Roco Egg.app" "$label" AtollRocoEgg
job="$stage/$label.plist"
/usr/bin/plutil -create xml1 "$job"
/usr/bin/plutil -insert Label -string "$label" "$job"
/usr/bin/plutil -insert ProgramArguments -json '[]' "$job"
/usr/bin/plutil -insert ProgramArguments.0 -string "$bin" "$job"
/usr/bin/plutil -insert LimitLoadToSessionType -string Aqua "$job"
/usr/bin/plutil -insert RunAtLoad -bool YES "$job"
/usr/bin/plutil -insert KeepAlive -bool YES "$job"
/usr/bin/plutil -insert ThrottleInterval -integer 30 "$job"
/usr/bin/plutil -insert StandardErrorPath -string "$support/agent.log" "$job"
/usr/bin/plutil -lint "$job"
unload_egg
if [[ -d "$app" ]]; then mv "$app" "$stage/previous.app"; fi
mv "$stage/Atoll Roco Egg.app" "$app"
mv "$job" "$plist"
/bin/launchctl bootstrap "$gui" "$plist"
echo "已添加登录启动项，正在检查 Atoll 连接。"
for i in {1..40}; do
    pid=$(/bin/launchctl print "$gui/$label" | /usr/bin/awk '/^[[:space:]]*pid =/ {print $3}')
    if [[ -n "$pid" && -f "$support/status.json" ]] &&
       [[ "$(/usr/bin/plutil -extract pid raw "$support/status.json")" == "$pid" ]] &&
       [[ "$(/usr/bin/plutil -extract tab raw "$support/status.json")" == true ]]; then
        /bin/bash status.sh
        exit 0
    fi
    sleep 1
done
echo "插件已安装，连接尚未确认。请检查 Atoll → 设置 → 扩展，以及 $support/agent.log。" >&2
/bin/bash status.sh
