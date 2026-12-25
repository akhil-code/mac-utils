#!/bin/bash
# Redraws docs/screenshot.png, the README screenshot, from the current panel with sample data.
set -euo pipefail
cd "$(dirname "$0")/.."

rm -f docs/screenshot.png
TEST_RUNNER_SCREENSHOT=1 xcodebuild test -project SudoBar.xcodeproj -scheme SudoBar \
    -destination "platform=macOS" -derivedDataPath build -only-testing:SudoBarTests/ScreenshotTests -quiet
test -f docs/screenshot.png
echo "Updated docs/screenshot.png"
