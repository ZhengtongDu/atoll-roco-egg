#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
unload_quota
rm -f "$plist" "$report"
rm -rf "$app"
printf '已移除额度插件及启动项，可在 Atoll 扩展设置中移除 %s 的授权。\n' "$label"
