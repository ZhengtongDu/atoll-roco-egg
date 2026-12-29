#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
check_bundle "$app" "$label" AtollQuota
"$bin" --check
attempts=1
if [[ "$*" == --wait ]]; then attempts=50; fi
for ((i=0; i<attempts; i++)); do
    pid=$(/bin/launchctl print "$gui/$label" | /usr/bin/awk '/^[[:space:]]*pid =/ {print $3}')
    if [[ -n "$pid" && -f "$report" ]] && [[ "$(/usr/bin/plutil -extract pid raw "$report")" == "$pid" ]]; then
        echo "额度插件运行中，进程 $pid"
        /usr/bin/plutil -extract summary raw "$report"
        ready=$(/usr/bin/plutil -extract ready raw "$report")
        if [[ "$ready" != 2 ]]; then
            echo "可用来源 $ready/2。请核对对应命令行工具的安装、登录与网络状态。" >&2
            exit 4
        fi
        exit 0
    fi
    sleep 1
done
echo "尚未收到本次启动的查询结果，请查看 $support/agent.log。" >&2
exit 1
