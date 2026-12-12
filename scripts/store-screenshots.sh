#!/bin/bash
# Captures the App Store screenshots: StoreScreenshotTour on each device class, in English and German,
# with a clean status bar and the light appearance.
#
#   scripts/store-screenshots.sh [output-dir]      default: build/store-shots
#
# Output: <output-dir>/<lang>/<class>/<name>.png, every screen the tour photographs. The six to eight
# picked for the listing are copied into docs/store/app-store/<lang>/<class>/ by hand.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build/store-shots}"
DD=build/dd
CLASSES=("iphone-6.9|iPhone 17 Pro Max" "iphone-6.3|iPhone 17 Pro" "ipad-13|iPad Pro 13-inch (M5)")
# STORE_CLASSES="iphone-6.3 ipad-13" limits the run to those classes.
ONLY="${STORE_CLASSES:-}"

xcodegen generate >/dev/null
mkdir -p "$OUT"

for entry in "${CLASSES[@]}"; do
  class="${entry%%|*}"; device="${entry#*|}"
  if [ -n "$ONLY" ] && [[ " $ONLY " != *" $class "* ]]; then continue; fi
  xcrun simctl boot "$device" 2>/dev/null || true
  xcrun simctl bootstatus "$device" >/dev/null
  xcrun simctl ui "$device" appearance light
  # A fresh install, so a companion picked in an earlier session does not show up on Home.
  xcrun simctl uninstall "$device" app.openendo.ios 2>/dev/null || true
  xcrun simctl status_bar "$device" override --time "9:41" --batteryState charged --batteryLevel 100 \
    --wifiBars 3 --cellularBars 4 --dataNetwork wifi

  xcodebuild build-for-testing -project EndoApp.xcodeproj -scheme EndoApp \
    -destination "platform=iOS Simulator,name=$device" -derivedDataPath "$DD" \
    CODE_SIGNING_ALLOWED=NO -quiet

  for lang in en de; do
    bundle="$OUT/$class-$lang.xcresult"
    raw="$OUT/raw-$class-$lang"
    rm -rf "$bundle" "$raw"
    TEST_RUNNER_STORE_LANG="$lang" xcodebuild test-without-building -project EndoApp.xcodeproj \
      -scheme EndoApp -destination "platform=iOS Simulator,name=$device" -derivedDataPath "$DD" \
      -only-testing:EndoAppUITests/StoreScreenshotTour -resultBundlePath "$bundle" -quiet
    xcrun xcresulttool export attachments --path "$bundle" --output-path "$raw"

    dest="$OUT/$lang/$class"
    mkdir -p "$dest"
    python3 - "$raw" "$dest" <<'PY'
import json, shutil, sys, os, re
raw, dest = sys.argv[1], sys.argv[2]
for test in json.load(open(os.path.join(raw, "manifest.json"))):
    for a in test.get("attachments", []):
        name = re.sub(r"_\d+_[0-9A-F-]{36}\.png$", "", a["suggestedHumanReadableName"])
        name = name[:-4] if name.endswith(".png") else name
        shutil.copy(os.path.join(raw, a["exportedFileName"]), os.path.join(dest, name + ".png"))
PY
  done
  xcrun simctl status_bar "$device" clear
done
echo "screenshots in $OUT"
