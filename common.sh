set -euo pipefail
umask 077
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin || "$(id -u)" == 0 ]]; then
    echo "请用 Mac 当前登录用户执行，无需 sudo。" >&2
    exit 1
fi
label=io.github.zhengtongdu.AtollRocoEgg
gui=gui/$(id -u)
support="$HOME/Library/Application Support/AtollRocoEgg"
app="$support/Atoll Roco Egg.app"
bin="$app/Contents/MacOS/AtollRocoEgg"
plist="$HOME/Library/LaunchAgents/$label.plist"
if [[ -L "$support" || -L "$app" || -L "$plist" ]]; then
    echo "安装目录含符号链接，已停止。" >&2
    exit 1
fi
if [[ -e "$app" && "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$label" ]]; then
    echo "此目录已有其他应用，已停止。" >&2
    exit 1
fi
if [[ -e "$plist" && "$(/usr/bin/plutil -extract ProgramArguments.0 raw "$plist")" != "$bin" ]]; then
    echo "此启动项属于其他程序，已停止。" >&2
    exit 1
fi
unload_egg() {
    if /bin/launchctl print "$gui/$label" >/dev/null 2>&1; then
        /bin/launchctl bootout "$gui/$label"
        for i in {1..20}; do
            if ! /bin/launchctl print "$gui/$label" >/dev/null 2>&1; then return; fi
            sleep 0.5
        done
        echo "插件尚未停止。" >&2
        exit 1
    fi
}
