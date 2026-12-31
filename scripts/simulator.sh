#!/bin/bash
# Taps through Contour in an iPhone simulator with an invented log, and keeps a picture of every screen in dist/shots.
set -euo pipefail
# Names of tests in Tests/ScreensTests.swift, or nothing for all.
ONLY=(); for T in "$@"; do ONLY+=("-only-testing:ContourTests/ScreensTests/$T"); done
cd "$(dirname "$0")/.."
SHOTS="$PWD/dist/shots"; mkdir -p "$SHOTS"
if [ ! -d Contour.xcodeproj ]; then command -v xcodegen >/dev/null || brew install xcodegen; xcodegen generate; fi
RUNTIME="$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys; print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if "iOS-26" in r["identifier"]][-1])')"
# The design was measured on this size, 375 points wide.
KIND="com.apple.CoreSimulator.SimDeviceType.${PHONE:-iPhone-13-mini}"
ID="$(xcrun simctl create Contour-check "$KIND" "$RUNTIME")"
xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID"
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState discharging --batteryLevel 60 || true
TEST_RUNNER_SHOTS="$SHOTS" xcodebuild test -project Contour.xcodeproj -scheme Contour -configuration Debug \
  -destination "id=$ID" ${ONLY[@]+"${ONLY[@]}"} -derivedDataPath dist/sim CODE_SIGN_IDENTITY=- > "$SHOTS/log.txt" 2>&1 && CODE=0 || CODE=$?
grep -E "error:|Test Case .*(passed|failed)|measured|\*\* TEST" "$SHOTS/log.txt" | sort -u | cut -c1-400
exit $CODE
