#!/bin/bash
# Build for the simulator, install, launch with the given arguments and save a screenshot.
#   scripts/sim.sh build
#   scripts/sim.sh shot <output.png> <launch arguments...>
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE="${DEVICE:-iPhone 17 Pro}"
APP=build/Build/Products/Debug-iphonesimulator/FreezeFirst.app

case "${1:-}" in
  build)
    xcodegen generate >/dev/null
    xcodebuild -project FreezeFirst.xcodeproj -scheme FreezeFirst \
      -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath build \
      -disablePackageRepositoryCache -skipPackagePluginValidation -skipMacroValidation \
      CODE_SIGNING_ALLOWED=NO build > build/last_build.log 2>&1 || true
    grep -E "error:|BUILD (SUCCEEDED|FAILED)" build/last_build.log | sort -u | head -40
    ;;
  shot)
    out="$2"; shift 2
    xcrun simctl bootstatus "$DEVICE" -b >/dev/null
    xcrun simctl terminate "$DEVICE" dev.freezefirst.app >/dev/null 2>&1 || true
    xcrun simctl install "$DEVICE" "$APP"
    xcrun simctl launch "$DEVICE" dev.freezefirst.app "$@" >/dev/null
    sleep "${WAIT:-4}"
    xcrun simctl io "$DEVICE" screenshot "$out" >/dev/null 2>&1
    echo "saved $out"
    ;;
  *)
    echo "usage: scripts/sim.sh build | shot <png> <args...>"; exit 1 ;;
esac
