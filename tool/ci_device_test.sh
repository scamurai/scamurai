#!/usr/bin/env bash
# CI device test (T-1.2.1, issue #83): installs the debug build on a running
# emulator, makes Scamurai the default SMS app, sends the shared dataset with
# the app closed, and fails if a blocked scam is still visible.
#
# Run from the repository root after `flutter build apk --debug`, with one
# emulator connected. `.github/workflows/device-test.yml` runs it on every
# commit; it also works locally against any emulator.
set -euo pipefail
# shellcheck disable=SC2154  # rc is set inside the trap
trap 'rc=$?; echo "ci_device_test.sh: line $LINENO failed (exit $rc): $BASH_COMMAND" >&2' ERR

package=com.technion.scamurai
apk=build/app/outputs/flutter-apk/app-debug.apk

echo "==> Waiting for the emulator to boot"
adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do
  sleep 2
done

# -g grants every runtime permission in the manifest (SMS, contacts,
# notifications), the same ones setup asks the senior for.
echo "==> Installing $apk"
adb install -r -g "$apk"

# Setup asks for the default SMS role through RoleManager; on an emulator the
# shell can grant it directly.
# Right after boot the role service often times out, so try a few times.
echo "==> Making Scamurai the default SMS app"
holders=""
for attempt in 1 2 3 4 5; do
  adb shell cmd role add-role-holder android.app.role.SMS "$package" 0 || true
  holders=$(adb shell cmd role get-role-holders android.app.role.SMS | tr -d '\r') || holders=""
  if [[ "$holders" == *"$package"* ]]; then
    break
  fi
  echo "    not yet (attempt $attempt of 5); retrying in 10 s"
  sleep 10
done
if [[ "$holders" != *"$package"* ]]; then
  echo "Scamurai is not the default SMS app (holders: '$holders')" >&2
  exit 1
fi

# Start the app once so Android takes it out of the "stopped" state, in which
# it would get no SMS broadcasts. `send --app-closed` then kills the process
# without force-stopping it, like a phone closing an app in the background.
echo "==> Opening Scamurai once"
adb shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 10

echo "==> Sending the dataset with the app closed"
dart tool/device_test.dart send --app-closed
# The last message needs time to be decided and stored before checking.
sleep 15
echo "==> Checking for leaks"
dart tool/device_test.dart check --fail-on-leak
