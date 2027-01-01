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
# The test Macs sometimes wait for ever for a piece of the simulator's own files, and the app then looks frozen. So these are read beforehand.
ROOT="$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys; print([r["runtimeRoot"] for r in json.load(sys.stdin)["runtimes"] if "iOS-26" in r["identifier"]][-1])')"
warm() { local T=$SECONDS; ( find "$1" -type f -size -2000k -print0 2>/dev/null | xargs -0 cat 2>/dev/null | wc -c ) > dist/warm.txt & local W=$!
  while kill -0 $W 2>/dev/null && [ $((SECONDS-T)) -lt 100 ]; do sleep 1; done
  if kill -0 $W 2>/dev/null; then say "reading $1 takes too long, going on"; pkill -P $W 2>/dev/null || true; else say "read $(tr -d ' ' < dist/warm.txt) bytes of $1 in $((SECONDS-T)) s"; fi; }
warm "$ROOT/usr/share/icu"; warm "$ROOT/System/Library/FeatureFlags"; warm "$ROOT/System/Library/Fonts"; for D in Frameworks PrivateFrameworks CoreServices; do warm "$ROOT/System/Library/$D"; done
say "memory: $(vm_stat | awk '/free|inactive|wired|compressor/ {printf "%s ", $0}' | tr -s ' ')"
xcrun simctl bootstatus "$ID"; say "the simulator is ready"
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState discharging --batteryLevel 60 || true
try() {
TEST_RUNNER_SHOTS="$SHOTS" xcodebuild test-without-building -project Contour.xcodeproj -scheme Contour -configuration Debug \
  -destination "id=$ID" ${ONLY[@]+"${ONLY[@]}"} -derivedDataPath dist/sim > "$SHOTS/log.txt" 2>&1 & X=$!
# A Mac that has not begun after seven minutes never will, and one that says nothing for eight is stuck.
( set +e; WAS=-1; STILL=0; BEGUN=0; while sleep 20 && kill -0 $X 2>/dev/null; do
    NOW=$(wc -c < "$SHOTS/log.txt"); if [ "$NOW" = "$WAS" ]; then STILL=$((STILL+20)); else STILL=0; fi; WAS=$NOW
    grep -q "Test Case .* started" "$SHOTS/log.txt" && BEGUN=480 || BEGUN=420
    if [ $STILL -ge $BEGUN ]; then echo "stopped: nothing happened for $STILL s" >> "$SHOTS/log.txt"; kill $X; sleep 10; kill -9 $X 2>/dev/null; fi
  done ) & GUARD=$!
wait $X && CODE=0 || CODE=$?; kill $GUARD 2>/dev/null || true
}
try
# a simulator that was not ready yet has tested nothing
if [ "$CODE" != 0 ] && { grep -q "failed to initialize for UI testing" "$SHOTS/log.txt" || ! grep -q "Test Case .* started" "$SHOTS/log.txt"; }; then say "once more, the simulator was not ready"; try; fi
# The Mac itself stood still: an app that is stuck stops by itself after a minute and a half and leaves a report. What was not done yet is done once more.
# The same when every single error is the Mac's own screen reader not answering. An error of the app itself is never excused.
READER="kAXError|Activation point invalid|Timed out while evaluating UI query"
if [ "$CODE" != 0 ] && grep -qE "stopped: nothing happened|BUILD INTERRUPTED|error: -\[.*($READER)" "$SHOTS/log.txt" && ! ls ~/Library/Logs/DiagnosticReports/Contour*.ips > /dev/null 2>&1 && ! grep "error: -\[" "$SHOTS/log.txt" | grep -qvE "$READER"; then
  REST=(); for O in ${ONLY[@]+"${ONLY[@]}"}; do grep -q "ScreensTests ${O##*/}\]' passed" "$SHOTS/log.txt" || REST+=("$O"); done
  say "once more, the Mac stood still: ${REST[*]-}"; cp "$SHOTS/log.txt" "$SHOTS/still-log.txt"
  xcrun simctl shutdown "$ID" || true; xcrun simctl boot "$ID" || true; xcrun simctl bootstatus "$ID" || true; xcrun simctl status_bar "$ID" override --time 9:41 --batteryState discharging --batteryLevel 60 || true
  ONLY=(${REST[@]+"${REST[@]}"}); try
fi
# what the app said when it stopped by itself
if grep -q "Lost connection to the application" "$SHOTS/log.txt"; then for i in 1 2 3 4 5 6 7 8; do [ -n "$(find ~/Library/Logs/DiagnosticReports -name "Contour*.ips" 2>/dev/null)" ] && break; sleep 10; done; fi
find ~/Library/Logs/DiagnosticReports -name "Contour*.ips" -exec cp {} "$SHOTS/" \; 2>/dev/null || true
# only when the report shows that the Mac's disk never answered, the tests that failed are done once more
if [ "$CODE" != 0 ] && ls "$SHOTS"/Contour*.ips > /dev/null 2>&1 && python3 scripts/disk-wait.py "$SHOTS"/Contour*.ips; then
  cp "$SHOTS/log.txt" "$SHOTS/first-log.txt"; AGAIN=(); for T in $(grep -oE "Test Case .*ScreensTests test[A-Za-z]+\]' failed" "$SHOTS/log.txt" | grep -oE "test[A-Za-z]+\]" | tr -d ']' | sort -u); do AGAIN+=("-only-testing:ContourTests/ScreensTests/$T"); done
  # a test that failed for another reason as well is not excused
  if [ ${#AGAIN[@]} -gt 0 ] && [ ${#AGAIN[@]} -le "$(ls "$SHOTS"/Contour*.ips | wc -l)" ]; then
    say "once more because of the disk: ${AGAIN[*]}"; mkdir -p "$SHOTS/first"; mv "$SHOTS"/Contour*.ips "$SHOTS/first/"; rm -f ~/Library/Logs/DiagnosticReports/Contour*.ips
    ONLY=("${AGAIN[@]}"); try; cat "$SHOTS/first-log.txt" | grep "Test Case .*passed" > "$SHOTS/passed-first.txt" || true
    # what the app said when it stopped by itself
    if grep -q "Lost connection to the application" "$SHOTS/log.txt"; then for i in 1 2 3 4 5 6 7 8; do [ -n "$(find ~/Library/Logs/DiagnosticReports -name "Contour*.ips" 2>/dev/null)" ] && break; sleep 10; done; fi
    find ~/Library/Logs/DiagnosticReports -name "Contour*.ips" -exec cp {} "$SHOTS/" \; 2>/dev/null || true
  fi
fi
code "$SHOTS/log.txt"; say "tapped"
# the app's own notes about a freeze
find ~/Library/Developer/CoreSimulator/Devices/"$ID"/data/Containers/Data -name contour-frozen.txt -size +0 -exec head -c 3000000 {} \; > "$SHOTS/frozen.txt" 2>/dev/null || true
if [ -s "$SHOTS/frozen.txt" ]; then echo "== frozen"; cut -c1-210 "$SHOTS/frozen.txt" | head -420; fi
# what the test was doing when it failed, and what the app was busy with
if [ "$CODE" != 0 ]; then
  grep -B 30 -E "error: -\[" "$SHOTS/log.txt" | cut -c1-200 | head -90 || true
fi
exit $CODE
