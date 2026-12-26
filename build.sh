#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
/usr/bin/swiftc -O Sources/CountryOnly.swift Sources/main.swift -o .build/AtlasBridge
/usr/bin/shasum -a 256 .build/AtlasBridge | /usr/bin/awk '{print $1}' > .build/AtlasBridge.sha256
echo "Built locally: .build/AtlasBridge"
