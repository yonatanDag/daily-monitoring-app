#!/bin/bash
# Makes MyTasks.xcodeproj from project.yml with the ready program of XcodeGen.
# Homebrew has none for Intel Macs any more. It compiled XcodeGen anew in every build, slowly, and failed when one download did.
set -euo pipefail

version=2.49.1
checksum=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

curl -fsSL --retry 5 --retry-all-errors -o "$work/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
echo "$checksum  $work/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$work/xcodegen.zip" -d "$work"
"$work/xcodegen/bin/xcodegen" generate
