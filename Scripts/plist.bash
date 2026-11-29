#!/bin/bash
set -euo pipefail
cd "${SRCROOT:-$(dirname "$0")/..}"
release=$(cat Release/next_release.txt)
[[ "$release" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Expected major.minor.patch in Release/next_release.txt' >&2; exit 1; }
buildid=$(git rev-parse --short HEAD)
builddate=$(date -u +%Y%m%d.%H%M%S)
output=${SCRIPT_OUTPUT_FILE_0:-build/PlistMacros.h}
mkdir -p "$(dirname "$output")"
cat > "$output" <<MACROS
#define BUILDID $buildid
#define BUILDDATE $builddate
#define BUILDVERSION $builddate
#define WHOAMI local
#define RELEASE $release
MACROS
