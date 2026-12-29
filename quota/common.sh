set -euo pipefail
umask 077
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin || "$(id -u)" == 0 ]]; then
    echo "请用 Mac 当前登录用户执行，无需 sudo。" >&2
    exit 1
fi
source ../arm64.sh
label=io.github.zhengtongdu.AtollQuota
gui=gui/$(id -u)
support="$HOME/Library/Application Support/AtollQuota"
app="$support/AtollQuota.app"
bin="$app/Contents/MacOS/AtollQuota"
plist="$HOME/Library/LaunchAgents/$label.plist"
report="$support/status.json"
for path in "$support" "$app" "$plist" "$report" "$support/agent.log"; do
    if [[ -L "$path" ]]; then
        echo "安装目录中有符号链接，已停止。" >&2
        exit 1
    fi
done
if [[ -e "$app" && "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$label" ]]; then
    echo "应用目录中已有其他程序。" >&2
    exit 1
fi
if [[ -e "$plist" && "$(/usr/bin/plutil -extract ProgramArguments.0 raw "$plist")" != "$bin" ]]; then
    echo "启动项属于其他程序。" >&2
    exit 1
fi
unload_quota() {
    if /bin/launchctl print "$gui/$label" >/dev/null 2>&1; then
        /bin/launchctl bootout "$gui/$label"
        for i in {1..20}; do
            if ! /bin/launchctl print "$gui/$label" >/dev/null 2>&1; then return 0; fi
            sleep 0.5
        done
        echo "额度插件尚未停止。" >&2
        return 1
    fi
}
find_quota_tools() {
    local location node_bin
    PATH="$PATH:$HOME/.local/bin:$HOME/.npm-global/bin:/opt/homebrew/bin:/usr/local/bin:/Applications/Codex.app/Contents/Resources"
    ATOLL_CODEX_BIN=$(type -P codex || true)
    ATOLL_AGY_BIN=$(type -P agy || true)
    node_bin=$(type -P node || true)
    local cli_path="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin"
    for location in "$ATOLL_CODEX_BIN" "$ATOLL_AGY_BIN" "$node_bin"; do
        if [[ -n "$location" ]]; then
            if [[ "$location" != /* || ! -x "$location" || "$location" == *:* ]]; then
                echo "请确认命令行程序的绝对路径。" >&2
                return 1
            fi
            cli_path="$(dirname "$location"):$cli_path"
        fi
    done
    if [[ -z "$ATOLL_CODEX_BIN" ]]; then echo "未找到 codex。" >&2; fi
    if [[ -z "$ATOLL_AGY_BIN" ]]; then echo "未找到 agy。" >&2; fi
    if [[ -z "$ATOLL_CODEX_BIN" && -z "$ATOLL_AGY_BIN" ]]; then
        echo "至少需要已登录的 Codex CLI 或 agy。" >&2
        return 1
    fi
    PATH="$cli_path"
    export ATOLL_CODEX_BIN ATOLL_AGY_BIN PATH
}
extract_quota() {
    local archive
    if [[ "$2" == --source ]]; then
        /bin/bash build.sh
        archive=.build/AtollQuota-arm64.zip
    else
        archive=../packages/AtollQuota-arm64.zip
        check_archive "$archive" release.sha256
    fi
    /usr/bin/ditto -x -k "$archive" "$1"
    check_bundle "$1/AtollQuota.app" "$label" AtollQuota
}
