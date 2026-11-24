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
  demo)
    # Record the UI walkthrough: scripts/sim.sh demo <output.mp4> [en|ko]
    out="$2"; lang="${3:-en}"
    xcodegen generate >/dev/null
    xcrun simctl bootstatus "$DEVICE" -b >/dev/null
    xcodebuild -project FreezeFirst.xcodeproj -scheme FreezeFirst \
      -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath build \
      -disablePackageRepositoryCache -skipPackagePluginValidation -skipMacroValidation \
      build-for-testing > build/last_test_build.log 2>&1 || true
    grep -E "error:|TEST BUILD (SUCCEEDED|FAILED)" build/last_test_build.log | sort -u | head -20
    # Never record an older build as if it were this one.
    grep -q "TEST BUILD SUCCEEDED" build/last_test_build.log || { echo "test build failed"; exit 1; }
    rm -f "$out"
    xcrun simctl io "$DEVICE" recordVideo --codec h264 --force "$out" > build/record.log 2>&1 &
    rec=$!
    python3 -c 'import time; print(time.time())' > build/record_start.txt
    sleep 2
    TEST_RUNNER_DEMO_LANG="$lang" xcodebuild -project FreezeFirst.xcodeproj -scheme FreezeFirst \
      -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath build \
      -disablePackageRepositoryCache -skipPackagePluginValidation -skipMacroValidation \
      test-without-building > build/last_test.log 2>&1 || true
    kill -INT "$rec" 2>/dev/null || true
    wait "$rec" 2>/dev/null || true
    grep -E "error:|XCTAssert|Test Case .* (passed|failed)|TEST EXECUTE (SUCCEEDED|FAILED)" build/last_test.log | head -20
    grep -ho "DEMOMARK .*" build/last_test.log | sort -u > build/marks.txt || true
    ls -la "$out"
    ;;
  *)
    echo "usage: scripts/sim.sh build | shot <png> <args...> | demo <mp4> [en|ko]"; exit 1 ;;
esac
