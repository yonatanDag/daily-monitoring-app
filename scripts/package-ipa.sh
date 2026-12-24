#!/bin/bash
# Usage: package-ipa.sh <path to .app> <output .ipa>
#
# The build has signing off, so the binaries carry no entitlements. AltStore reads the App Group
# from the entitlements inside each binary. An ad-hoc signature ("-") puts them there. It uses
# no account and no certificate, and the sideloading tool replaces it.
set -euo pipefail

app="$1"
output="$2"
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir "$work/Payload"
cp -R "$app" "$work/Payload/"
app="$work/Payload/$(basename "$app")"

group="$(/usr/libexec/PlistBuddy -c 'Print :AppGroupID' "$app/Info.plist")"
sed "s/\$(APP_GROUP_ID)/$group/" "$here/../Config/Shared.entitlements" > "$work/app.entitlements"
plutil -lint "$work/app.entitlements"

# The inner bundle first: signing the app seals what is inside it.
for bundle in "$app"/PlugIns/*.appex "$app"; do
  # AltStore drops other characters from the name, and Apple rejects what is left when it is blank.
  name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$bundle/Info.plist")"
  if ! LC_ALL=C grep -Eq '^[A-Za-z0-9 ]*[A-Za-z0-9][A-Za-z0-9 ]*$' <<< "$name"; then
    echo "::error::$(basename "$bundle") needs a display name in English letters and digits"
    exit 1
  fi
  if ! plutil -p "$bundle/he.lproj/InfoPlist.strings" | grep -q CFBundleDisplayName; then
    echo "::error::$(basename "$bundle") has no Hebrew display name"
    exit 1
  fi
  codesign --force --sign - --entitlements "$work/app.entitlements" --generate-entitlement-der "$bundle"
  codesign -d --entitlements - --xml "$bundle" 2>/dev/null > "$work/check.plist"
  if ! grep -q "<string>$group</string>" "$work/check.plist"; then
    echo "::error::$(basename "$bundle") does not carry the App Group $group"
    exit 1
  fi
  echo "$(basename "$bundle"): $group"
done

mkdir -p "$(dirname "$output")"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
rm -f "$output"
(cd "$work" && zip -qry "$output" Payload)
