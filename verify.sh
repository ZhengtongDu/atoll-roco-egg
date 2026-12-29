#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ./arm64.sh
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
check_archive packages/AtollRocoEgg-arm64.zip release.sha256
check_archive packages/AtollQuota-arm64.zip quota/release.sha256
/usr/bin/ditto -x -k packages/AtollRocoEgg-arm64.zip "$stage"
/usr/bin/ditto -x -k packages/AtollQuota-arm64.zip "$stage"
check_bundle "$stage/Atoll Roco Egg.app" io.github.zhengtongdu.AtollRocoEgg AtollRocoEgg
check_bundle "$stage/AtollQuota.app" io.github.zhengtongdu.AtollQuota AtollQuota
