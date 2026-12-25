#!/bin/bash
# Runs xcodebuild. When it fails, the errors are also shown on the page of the build.
set -uo pipefail

log="$(mktemp)"
xcodebuild "$@" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if [ "$status" -ne 0 ]; then
  grep -E '^/.*: error: ' "$log" | sort -u | head -10 | sed "s|^$PWD/||" |
    sed -E 's|^([^:]+):([0-9]+):([0-9]+:)? error: (.*)$|::error file=\1,line=\2::\4|'
fi
exit "$status"
