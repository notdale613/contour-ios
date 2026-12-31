#!/bin/bash
# Taps through Contour in an iPhone simulator with an invented log, and keeps a picture of every screen in dist/shots.
#   scripts/simulator.sh [tests]         builds it and taps through it
#   scripts/simulator.sh build           only builds it, while the simulator starts
#   scripts/simulator.sh tap [tests]     only taps, after a build
# Tests are the names in Tests/ScreensTests.swift, or nothing for all.
set -euo pipefail
cd "$(dirname "$0")/.."
STAGE=both; case "${1:-}" in build|tap) STAGE="$1"; shift;; esac
ONLY=(); for T in "$@"; do ONLY+=("-only-testing:ContourTests/ScreensTests/$T"); done
SHOTS="$PWD/dist/shots"; mkdir -p "$SHOTS"
say() { echo "[$SECONDS s] $*"; }
code() { grep -E "error:|Test Case .*(passed|failed)|measured|\*\* " "$1" | sort -u | cut -c1-400 || true; }

if [ "$STAGE" != tap ]; then
  RUNTIME="$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys; print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if "iOS-26" in r["identifier"]][-1])')"
  # The design was measured on this size, 375 points wide.
  ID="$(xcrun simctl create Contour-check "com.apple.CoreSimulator.SimDeviceType.${PHONE:-iPhone-13-mini}" "$RUNTIME")"
  echo "$ID" > dist/phone; xcrun simctl boot "$ID"; say "the simulator is starting"
  [ -d Contour.xcodeproj ] || scripts/xcodegen.sh
  xcodebuild build-for-testing -project Contour.xcodeproj -scheme Contour -configuration Debug -destination "id=$ID" \
    -derivedDataPath dist/sim CODE_SIGN_IDENTITY=- COMPILER_INDEX_STORE_ENABLE=NO > "$SHOTS/build.txt" 2>&1 && CODE=0 || CODE=$?
  code "$SHOTS/build.txt"; say "built, compiled $(grep -c '^SwiftCompile ' "$SHOTS/build.txt" || true) parts"
  [ "$CODE" = 0 ] || exit "$CODE"
fi
[ "$STAGE" != build ] || exit 0

ID="$(cat dist/phone)"
xcrun simctl bootstatus "$ID"; say "the simulator is ready"
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState discharging --batteryLevel 60 || true
TEST_RUNNER_SHOTS="$SHOTS" xcodebuild test-without-building -project Contour.xcodeproj -scheme Contour -configuration Debug \
  -destination "id=$ID" ${ONLY[@]+"${ONLY[@]}"} -derivedDataPath dist/sim > "$SHOTS/log.txt" 2>&1 && CODE=0 || CODE=$?
code "$SHOTS/log.txt"; say "tapped"
exit $CODE
