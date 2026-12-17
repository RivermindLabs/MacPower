#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
bin=$(swift build -c release --show-bin-path)
app="Mac Power.app"
temp=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$temp"' EXIT
contents="$temp/$app/Contents"
mkdir -p "$contents"/{MacOS,Helpers,Resources}
cp Info.plist "$contents/"
cp "$bin/MacPower" "$contents/MacOS/"
cp Vendor/macmon/macmon "$contents/Helpers/"
cp Vendor/macmon/LICENSE "$contents/Resources/macmon-License.txt"
codesign --force --sign - "$temp/$app"
codesign --verify --strict --deep "$temp/$app"

if [[ -d "$app" ]]; then
    mv "$app" "$temp/previous.app"
fi
if ! mv "$temp/$app" "$app"; then
    if [[ -d "$temp/previous.app" ]]; then mv "$temp/previous.app" "$app"; fi
    exit 1
fi
