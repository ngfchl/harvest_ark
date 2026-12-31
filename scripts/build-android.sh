#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 scripts/stage-arkts.py
export JAVA_HOME="${JAVA_HOME:-/Users/ngf/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-/Users/ngf/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ACEBUILDFLAG=true
cd .arkui-x/android
./gradlew assembleDebug
