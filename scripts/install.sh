#!/bin/bash
# Builds the Release app, installs it in /Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

app="Mac Power Utils"
xcodebuild -project MacPowerUtils.xcodeproj -scheme MacPowerUtils -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath build -quiet build

pkill -x "$app" && sleep 1 || true
rm -rf "/Applications/$app.app"
ditto "build/Build/Products/Release/$app.app" "/Applications/$app.app"
open "/Applications/$app.app"
echo "Installed /Applications/$app.app"
