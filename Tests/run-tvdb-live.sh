#!/bin/bash
# Explicit network test, kept separate from the offline suite/CI.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -d build/Release/MetaZKit.framework ]] || { echo 'Run ./build.sh first.' >&2; exit 2; }
mkdir -p build/tests
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path build/tests/ModuleCache \
    -F build/Release -framework MetaZKit \
    -Xlinker -rpath -Xlinker "$PWD/build/Release" \
    Plugins/TheTVDB3/src/{JSON,Token,Search,Plugin}.swift Tests/TVDBLiveTests.swift \
    -o build/tests/tvdb-live
DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/tvdb-live "${1:-Config/ProviderKeys.local.plist}"
