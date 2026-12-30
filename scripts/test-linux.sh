#!/bin/bash
# Runs the unit tests of `Shared` on Linux, in about a minute and without a Mac. Needs Docker and the image swift:6.1-noble.
# The screens are only checked for syntax. The build on GitHub still decides.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work="${TMPDIR:-/tmp}/tasks-linux"
tests="$work/Tests/SharedTests"
rm -rf "$tests"
mkdir -p "$tests" "$work/Sources/Empty"
cp "$root"/Shared/*.swift "$root"/Tests/*.swift "$root"/scripts/linux/Shims.swift "$tests/"
# These need SwiftUI or UserNotifications.
rm "$tests"/{Look,RemindersCenter,Renewal,RenewalTests}.swift
echo 'let empty = 0' > "$work/Sources/Empty/Empty.swift"
cat > "$work/Package.swift" <<'SWIFT'
// swift-tools-version:6.0
import PackageDescription
let package = Package(name: "SharedOnLinux", targets: [.target(name: "Empty"), .testTarget(name: "SharedTests", dependencies: ["Empty"])])
SWIFT

docker run --rm --network none -e TZ=Asia/Jerusalem -v "$work:/work" -v "$root:/app:ro" -w /work swift:6.1-noble bash -c '
  set -e
  for file in /app/{App,Shared,Widget,WidgetViews}/*.swift; do swiftc -frontend -parse "$file"; done
  swift test'
