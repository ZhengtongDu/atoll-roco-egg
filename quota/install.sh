#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
if [[ "$#" != 0 && "$*" != --source ]]; then
    echo "用法 bash quota/install.sh [--source]" >&2
    exit 1
fi
mkdir -p "$support" "$HOME/Library/LaunchAgents"
stage=$(mktemp -d "$support/install.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
extract_quota "$stage" "$*"
find_quota_tools
if ! /usr/bin/open -g -b com.Ebullioscopic.Atoll; then
    echo "请先安装并启动 Atoll。" >&2
    exit 1
fi
new="$stage/AtollQuota.app/Contents/MacOS/AtollQuota"
action=--enable
if [[ -e "$app" ]]; then action=--check; fi
if ! "$new" "$action"; then
    echo "请确认 Atoll 已运行，并在扩展设置中启用第三方扩展和额度插件。" >&2
    exit 1
fi
job="$stage/$label.plist"
/usr/bin/plutil -create xml1 "$job"
/usr/bin/plutil -insert Label -string "$label" "$job"
/usr/bin/plutil -insert ProgramArguments -json '[]' "$job"
/usr/bin/plutil -insert ProgramArguments.0 -string "$bin" "$job"
/usr/bin/plutil -insert EnvironmentVariables -json '{}' "$job"
for key in PATH ATOLL_CODEX_BIN ATOLL_AGY_BIN; do
    /usr/bin/plutil -insert "EnvironmentVariables.$key" -string "${!key}" "$job"
done
/usr/bin/plutil -insert LimitLoadToSessionType -string Aqua "$job"
/usr/bin/plutil -insert RunAtLoad -bool YES "$job"
/usr/bin/plutil -insert KeepAlive -bool YES "$job"
/usr/bin/plutil -insert ThrottleInterval -integer 30 "$job"
/usr/bin/plutil -insert StandardErrorPath -string "$support/agent.log" "$job"
/usr/bin/plutil -lint "$job"
unload_quota
if [[ -d "$app" ]]; then mv "$app" "$stage/previous.app"; fi
if [[ -f "$plist" ]]; then mv "$plist" "$stage/previous.plist"; fi
if ! mv "$stage/AtollQuota.app" "$app" || ! mv "$job" "$plist" ||
   ! /bin/launchctl bootstrap "$gui" "$plist"; then
    echo "启动失败，正在恢复安装前的文件。" >&2
    if [[ -d "$app" ]]; then mv "$app" "$stage/failed.app"; fi
    if [[ -f "$plist" ]]; then mv "$plist" "$stage/failed.plist"; fi
    if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$app"; fi
    if [[ -f "$stage/previous.plist" ]]; then
        mv "$stage/previous.plist" "$plist"
        /bin/launchctl bootstrap "$gui" "$plist"
    fi
    exit 1
fi
echo "已安装额度插件，正在核对首次查询。"
/bin/bash status.sh --wait
