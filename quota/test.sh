#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
extract_quota "$stage" "$*"
find_quota_tools
"$stage/AtollQuota.app/Contents/MacOS/AtollQuota" --query
