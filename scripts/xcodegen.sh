#!/bin/bash
# Makes Contour.xcodeproj. Fetches XcodeGen when it is not there: a fixed version, checked, and much quicker than Homebrew.
set -euo pipefail
cd "$(dirname "$0")/.."
V=2.45.0 SUM=fb55d430229e0c00c4c354e682f2ac86f413f28468fbf83cd8b85d0a703a0fdb
X="$(command -v xcodegen || true)"
if [ -z "$X" ]; then
  D="$PWD/dist/tools"; X="$D/xcodegen/bin/xcodegen"
  if [ ! -x "$X" ]; then
    mkdir -p "$D"; curl --http1.1 --retry 5 --retry-all-errors -fsSL --retry 3 -o "$D/x.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$V/xcodegen.zip"
    echo "$SUM  $D/x.zip" | shasum -a 256 -c - && unzip -qo "$D/x.zip" -d "$D"
  fi
fi
"$X" generate
