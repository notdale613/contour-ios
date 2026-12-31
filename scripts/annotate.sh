#!/bin/bash
# Runs a command and shows its errors on the summary page of the GitHub run, so nobody has to dig through the log.
set -uo pipefail
LOG="$(mktemp)"
"$@" 2>&1 | tee "$LOG"
CODE=$?
if [ "$CODE" != 0 ]; then
  ALL="$({ grep -E "error:|\*\* .* FAILED|closed by itself|error: -\[" "$LOG" | sort -u | head -40; tail -2 "$LOG"; })"; ALL="${ALL//$PWD\//}"; ALL="${ALL//%/%25}"; echo "::error::${ALL//$'\n'/%0A}"
fi
exit "$CODE"
