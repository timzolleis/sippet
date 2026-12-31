#!/bin/bash
# Screenshots of the sample library (-SippetDemo) on one simulator, for the App Store and for before/after diffs.
#   ios/scripts/screenshots.sh <outdir> ["iPhone 18 Pro Max"]   # 6.9" set; "iPad Pro 13-inch (M5)" for 13"
# Status bar at 9:41, full battery. SHOTS_LANGUAGE=de for the German set.
set -euo pipefail
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
cd "$(git rev-parse --show-toplevel)"
OUT=$1
NAME=${2:-iPhone 17}
LANGUAGE=${SHOTS_LANGUAGE:-en}
DEV=$(xcrun simctl list devices available | grep -F "    $NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[[ -n $DEV ]] || { echo "no simulator named $NAME" >&2; exit 1; }
mkdir -p "$OUT"

xcrun simctl boot "$DEV" 2>/dev/null || true
xcodebuild -project ios/Sippet.xcodeproj -scheme Sippet -destination "id=$DEV" -derivedDataPath build/screenshots \
  build CODE_SIGNING_ALLOWED=NO -quiet
xcrun simctl install "$DEV" build/screenshots/Build/Products/Debug-iphonesimulator/Sippet.app
xcrun simctl status_bar "$DEV" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null || true

shot() {
  local name=$1; shift
  xcrun simctl terminate "$DEV" de.bastelboxx.sippet 2>/dev/null || true
  xcrun simctl launch "$DEV" de.bastelboxx.sippet -AppleLanguages "($LANGUAGE)" -SippetDemo "$@" >/dev/null
  sleep "${WAIT:-4}"
  xcrun simctl io "$DEV" screenshot "$OUT/$name.png" >/dev/null 2>&1
}

shot 01-library
shot 02-sidebar -SippetSelect sidebar
shot 03-recipe -SippetOpen recipe:zupf
WAIT=5 shot 04-steps -SippetOpen table:rcp_zupfkuchen -SippetScrollSteps
shot 05-cook -SippetOpen cook:rcp_zupfkuchen:7
WAIT=6 shot 06-table -SippetOpen table:rcp_zupfkuchen -SippetLandscape
xcrun simctl terminate "$DEV" de.bastelboxx.sippet 2>/dev/null || true
sleep 1
shot 07-shopping -SippetOpen recipe:zupf -SippetShopping
shot 08-settings -SippetSettings
shot 09-trash -SippetSelect trash
shot 10-tags -SippetSheet tags
shot 11-offline -SippetOffline
shot 12-collection -SippetSelect "collection:Kuchen & Gebäck"
WAIT=5 shot 13-spaghetti -SippetOpen table:rcp_spaghetti -SippetScrollSteps
shot 14-yield6 -SippetOpen table:rcp_zupfkuchen:6
echo "$(ls "$OUT" | wc -l | tr -d ' ') screenshots in $OUT"
