#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ./arm64.sh
check_archive packages/AtollRocoEgg-arm64.zip release.sha256
check_archive packages/AtollQuota-arm64.zip quota/release.sha256
egg=0
quota=0
/bin/bash install.sh --release || egg=$?
/bin/bash quota/install.sh || quota=$?
if [[ "$egg" != 0 || "$quota" != 0 ]]; then
    echo "检查未全部通过。远行商人返回 $egg，额度插件返回 $quota。请查看上方各项提示。" >&2
    exit 1
fi
echo "远行商人与额度插件均已通过检查。"
