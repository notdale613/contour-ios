#!/bin/bash
# Runs a command and shows its errors on the summary page of the GitHub run, so nobody has to dig through the log.
set -uo pipefail
LOG="$(mktemp)"
"$@" 2>&1 | tee "$LOG"
CODE=$?
if [ "$CODE" != 0 ]; then
  { grep -E "error:|\*\* .* FAILED|closed by itself" "$LOG" | sort -u | head -8; tail -2 "$LOG"; } | while IFS= read -r line; do echo "::error::${line//$PWD\//}"; done
fi
exit "$CODE"
