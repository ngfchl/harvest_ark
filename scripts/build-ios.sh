#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-device}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
python3 scripts/stage-arkts.py
mkdir -p .arkui-x/ios/build/outputs/app
if [[ "$mode" == "simulator" ]]; then
  xcodebuild -project .arkui-x/ios/app.xcodeproj -target app -configuration Debug \
    -sdk iphonesimulator -arch arm64 CODE_SIGNING_ALLOWED=NO \
    CONFIGURATION_BUILD_DIR="$PWD/.arkui-x/ios/build/outputs/app" build
  python3 scripts/fix-ios-frameworks.py
  echo "模拟器应用：$PWD/.arkui-x/ios/build/outputs/app/app.app"
else
  xcodebuild -project .arkui-x/ios/app.xcodeproj -target app -configuration Debug \
    -sdk iphoneos -arch arm64 CODE_SIGNING_ALLOWED=NO \
    CONFIGURATION_BUILD_DIR="$PWD/.arkui-x/ios/build/outputs/device" build
  python3 scripts/package-ios-unsigned.py
fi
