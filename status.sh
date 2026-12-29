#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
/bin/launchctl print "$gui/$label" | /usr/bin/awk '/^\t(pid|state|last exit code) =/ {print}'
"$bin" --status
for key in enableThirdPartyExtensions enableExtensionLiveActivities enableExtensionNotchExperiences enableExtensionNotchTabs enableExtensionNotchInteractiveWebViews; do
    if flag=$(/usr/bin/defaults read com.Ebullioscopic.Atoll "$key" 2>/dev/null) && [[ "$flag" == 0 ]]; then
        echo "Atoll 的 $key 当前已关闭，请打开相应扩展选项。" >&2
        exit 1
    fi
done
