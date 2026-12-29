#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
unload_egg
if [[ -x "$bin" ]]; then
    if ! "$bin" --remove; then
        printf 'Atoll 未确认关闭。请在 Atoll 的扩展设置中移除 %s。\n' "$label" >&2
    fi
fi
rm -f "$plist"
rm -rf "$app"
printf '已移除远行商人及其启动项。保留查询记录及日志于 %s。\n' "$support"
