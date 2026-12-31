#!/bin/bash
# Starts Contour in an iPhone simulator, checks that it stays open, and takes pictures into dist/.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
[ -d Contour.xcodeproj ] || xcodegen generate
xcodebuild build -quiet -project Contour.xcodeproj -scheme Contour -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath dist/sim CODE_SIGN_IDENTITY=-
ID="$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next(d["udid"] for v in json.load(sys.stdin)["devices"].values() for d in v if d["name"].startswith("iPhone 1")))')"
xcrun simctl boot "$ID" || true
xcrun simctl bootstatus "$ID"
xcrun simctl install "$ID" dist/sim/Build/Products/Debug-iphonesimulator/Contour.app
OUT="$(xcrun simctl launch "$ID" com.example.contour)"; echo "$OUT"; PID="${OUT##*: }"
sleep 20; xcrun simctl io "$ID" screenshot dist/launch.png
kill -0 "$PID" || { echo "Contour closed by itself"; exit 1; }
