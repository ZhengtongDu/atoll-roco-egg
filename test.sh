#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
/usr/bin/xcrun swiftc -swift-version 5 Sources/Merchant.swift Tests/Live.swift -o .build/live
.build/live
