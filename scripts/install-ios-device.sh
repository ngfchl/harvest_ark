#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
device="${1:-00008101-000E35040A83001E}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
python3 scripts/stage-arkts.py
xcodebuild -project .arkui-x/ios/app.xcodeproj -scheme app -configuration Debug \
  -sdk iphoneos -destination "id=$device" -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  DEVELOPMENT_TEAM=6A4B7VT47N PRODUCT_BUNDLE_IDENTIFIER=com.harvest.ark build
app=$(xcodebuild -project .arkui-x/ios/app.xcodeproj -scheme app -configuration Debug -sdk iphoneos -showBuildSettings 2>/dev/null | sed -n 's/^    TARGET_BUILD_DIR = //p' | tail -1)/app.app
xcrun devicectl device install app --device "$device" "$app"
xcrun devicectl device process launch --device "$device" com.harvest.ark
