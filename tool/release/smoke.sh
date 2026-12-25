#!/usr/bin/env bash
# Run on a clean emulator. A successful launch intent alone can mask a crash.
set -euo pipefail
package=com.technion.scamurai
adb install "${1:?Pass the signed APK path}"
adb shell am start -W -n "$package/.MainActivity" | tee "$RUNNER_TEMP/launch.log"
grep -q '^Status: ok' "$RUNNER_TEMP/launch.log"
sleep 5
adb shell pidof "$package"
adb shell dumpsys activity activities |
  grep -E '(topResumedActivity|mResumedActivity).*com\.technion\.scamurai/\.MainActivity'
# Require an accessible button from Flutter, regardless of the device language.
adb shell uiautomator dump /sdcard/release-launch.xml
adb exec-out cat /sdcard/release-launch.xml |
  grep -E 'package="com\.technion\.scamurai" content-desc="[^"]+"[^>]*clickable="true"' >/dev/null
echo 'Scamurai rendered an interactive screen.'
