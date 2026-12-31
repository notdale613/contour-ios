#!/bin/bash
# Uses the newest Xcode 26 on this Mac.
X="$(ls -d /Applications/Xcode_26*.app 2>/dev/null | sort -V | tail -1)"
[ -z "$X" ] || sudo xcode-select -s "$X"
xcodebuild -version
