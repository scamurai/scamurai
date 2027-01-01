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
cp build/device_test_report.md build/device_test_filter_report.md

# Strict mode (issue #123): a contact and a sender the user added must arrive;
# everyone else must be hidden, with no notification. Setup has no choice of
# mode yet, so the app's own files are written directly.
echo "==> Strict mode: one contact, one whitelisted sender"
put_file() {
  printf '%s' "$2" > build/device_file.json
  adb push build/device_file.json /data/local/tmp/device_file.json >/dev/null
  adb shell run-as "$package" cp /data/local/tmp/device_file.json "files/$1"
}
put_file protection_mode.json '{"mode":"strict"}'
put_file personal_whitelist.json '{"senders":["0500000702"],"websites":[]}'
contacts=content://com.android.contacts
adb shell content insert --uri "$contacts/raw_contacts" \
  --bind account_type:n: --bind account_name:n:
contact=$(adb shell content query --uri "$contacts/raw_contacts" \
  --projection _id | tr -d '\r' | sed -n 's/.*_id=\([0-9]*\).*/\1/p' | sort -n | tail -1)
adb shell content insert --uri "$contacts/data" \
  --bind "raw_contact_id:i:$contact" \
  --bind mimetype:s:vnd.android.cursor.item/phone_v2 --bind data1:s:0500000701
adb shell content insert --uri "$contacts/data" \
  --bind "raw_contact_id:i:$contact" \
  --bind mimetype:s:vnd.android.cursor.item/name --bind data1:s:Dana

dart tool/device_test.dart send --app-closed \
  --dataset test/data/strict_mode_cases.json
sleep 15
dart tool/device_test.dart check --fail-on-leak --require-timing \
  --require-verdicts
mv build/device_test_report.md build/device_test_strict_report.md

# Issue #222: a number abroad that ends like Dana's is not Dana. Her own
# number is, written with +972 or with 0. Strict mode has the same check in
# its dataset above.
echo "==> Filter mode: a number that only ends like a contact's"
# Gil is saved without the first 0 of his number, as some people do.
adb shell content insert --uri "$contacts/raw_contacts" \
  --bind account_type:n: --bind account_name:n:
gil=$(adb shell content query --uri "$contacts/raw_contacts" \
  --projection _id | tr -d '\r' | sed -n 's/.*_id=\([0-9]*\).*/\1/p' | sort -n | tail -1)
adb shell content insert --uri "$contacts/data" \
  --bind "raw_contact_id:i:$gil" \
  --bind mimetype:s:vnd.android.cursor.item/phone_v2 --bind data1:s:500000704
put_file protection_mode.json '{"mode":"filter"}'
dart tool/device_test.dart send --app-closed \
  --dataset test/data/contact_number_cases.json
sleep 15
dart tool/device_test.dart check --fail-on-leak --require-verdicts
mv build/device_test_report.md build/device_test_numbers_report.md
{
  cat build/device_test_filter_report.md
  printf '\n\n# Strict mode\n\n'
  cat build/device_test_strict_report.md
  printf '\n\n# Numbers that end like a contact\n\n'
  cat build/device_test_numbers_report.md
} > build/device_test_report.md
