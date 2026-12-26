#!/bin/bash
# Runs xcodebuild. When it fails, the errors are also shown on the page of the build.
set -uo pipefail

log="$(mktemp)"
for try in 1 2 3; do
  xcodebuild "$@" 2>&1 | tee "$log"
  status=${PIPESTATUS[0]}
  # 70 is not an error in the code. Mostly the simulator of a slow machine is not ready yet.
  [ "$status" -eq 70 ] || break
  grep -E '^xcodebuild: error: ' -A3 "$log" | tr '\n' ' ' | cut -c1-500 | sed "s|^|::warning::try $try: |"
  echo
  xcrun simctl list devices available || true
  sleep 30
done
if [ "$status" -ne 0 ]; then
  grep -E '^/.*: error: ' "$log" | sort -u | head -10 | sed "s|^$PWD/||" |
    sed -E 's|^([^:]+):([0-9]+):([0-9]+:)? error: (.*)$|::error file=\1,line=\2::\4|'
fi
exit "$status"
