#!/bin/bash
# Archives Sippet for the App Store and exports it; `--upload` sends it to App Store Connect instead.
# The build number is the commit count, so every upload from a new commit is newer than the last. Run from a clean
# tree on the commit you mean to ship.
#
# Upload signs in as the Xcode account, or with an App Store Connect API key:
#   ASC_KEY_PATH=~/.appstoreconnect/AuthKey_XXXX.p8 ASC_KEY_ID=XXXX ASC_ISSUER_ID=uuid ios/scripts/archive.sh --upload
set -euo pipefail
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
cd "$(git rev-parse --show-toplevel)"

if [[ -n $(git status --porcelain -- ios) ]]; then
  echo "ios/ has uncommitted changes; the build number would name a commit that isn't what's built." >&2
  exit 1
fi

BUILD=$(git rev-list --count HEAD)
OUT=build/archive/$BUILD
DESTINATION=export
[[ ${1:-} == --upload ]] && DESTINATION=upload

AUTH=()
if [[ -n ${ASC_KEY_PATH:-} ]]; then
  AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

mkdir -p "$OUT"
cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$DESTINATION</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>FSWQJNJ9FW</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

echo "Sippet build $BUILD → $OUT"
xcodebuild archive -project ios/Sippet.xcodeproj -scheme Sippet -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$OUT/Sippet.xcarchive" \
  CURRENT_PROJECT_VERSION="$BUILD" -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} -quiet

xcodebuild -exportArchive -archivePath "$OUT/Sippet.xcarchive" -exportPath "$OUT" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} -quiet

[[ $DESTINATION == upload ]] && echo "Uploaded build $BUILD." || echo "Exported $OUT/Sippet.ipa (build $BUILD)."
