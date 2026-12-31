#!/bin/bash
# Makes dist/Contour.ipa, signed for TestFlight, and uploads it. Runs on a Mac with Xcode 26 or newer.
#   scripts/build.sh archive   makes the archive only, needs no Apple account
#   scripts/build.sh upload    archive, sign, check, upload
# upload needs: APPLE_TEAM_ID BUNDLE_ID ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_FILE (path of the .p8 file)
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-archive}"
BUNDLE_ID="${BUNDLE_ID:-com.example.contour}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d.%H%M)}"
command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate
mkdir -p dist

# The archive is not signed by a developer certificate. That way no test device has to be registered
# and no development certificate is used up. The real signing happens in the export below.
xcodebuild archive -project Contour.xcodeproj -scheme Contour -configuration Release \
  -destination 'generic/platform=iOS' -archivePath dist/Contour.xcarchive \
  CONTOUR_BUNDLE_ID="$BUNDLE_ID" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" CODE_SIGNING_ALLOWED=NO
APP=dist/Contour.xcarchive/Products/Applications/Contour.app
# The export takes the app's permissions from its signature, so give it one that holds Apple Health.
codesign --force --sign - --entitlements Contour/Contour.entitlements "$APP"
codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q com.apple.developer.healthkit || { echo "The archive lost its Apple Health permission"; exit 1; }
test -f "$APP/web/index.html" || { echo "The screens are missing from the app"; exit 1; }
echo "Archive ready: $BUNDLE_ID, build $BUILD_NUMBER"
[ "$MODE" = upload ] || exit 0

for v in APPLE_TEAM_ID ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_FILE; do [ -n "${!v:-}" ] || { echo "$v is not set"; exit 1; }; done
[ "$BUNDLE_ID" != com.example.contour ] || { echo "Set BUNDLE_ID to the App ID made for Contour"; exit 1; }
KEY="$(cd "$(dirname "$ASC_KEY_FILE")" && pwd)/$(basename "$ASC_KEY_FILE")"
cat > dist/export.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>export</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$APPLE_TEAM_ID</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
P
AUTH=(-authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
xcodebuild -exportArchive -archivePath dist/Contour.xcarchive -exportPath dist -exportOptionsPlist dist/export.plist -allowProvisioningUpdates "${AUTH[@]}"

CHECK="$(mktemp -d)"
unzip -q dist/Contour.ipa -d "$CHECK"
codesign -d --entitlements - --xml "$CHECK/Payload/Contour.app" 2>/dev/null | grep -q com.apple.developer.healthkit || { echo "The signed app has no Apple Health permission. Turn on HealthKit for the App ID, then run this again."; exit 1; }

export API_PRIVATE_KEYS_DIR="$(mktemp -d)"
cp "$KEY" "$API_PRIVATE_KEYS_DIR/AuthKey_$ASC_KEY_ID.p8"
xcrun altool --upload-app --type ios --file dist/Contour.ipa --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
echo "Uploaded build $BUILD_NUMBER. Apple usually needs a few minutes to process it."
