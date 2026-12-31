# Scamurai · SafeSMS

Scamurai is an Android SMS app for older adults. It helps users avoid fraud and phishing by screening incoming texts before they reach the inbox. The app appears as **SafeSMS** on Android.

This README describes [version 0.2.0](https://github.com/scamurai/scamurai/releases/tag/v0.2.0) (build 2), released on 25 December 2026.

## What the app does

- **Two protection modes.** *Filter for me* delivers ordinary messages and hides suspicious ones. *Only people I know* also hides messages from anyone who is not a contact or a trusted sender.
- **Offline filter.** Bundled rules, a list of known scam websites and a check that a link belongs to the organisation the message names. Hidden messages stay out of the Android SMS inbox and cause no notification.
- **Spam folder.** Hidden messages are kept encrypted on the phone for 30 days, in two groups: unknown senders, and blocked as scam. The scam group opens with a PIN. A message hidden by mistake can be returned to the inbox.
- **Trust labels.** Known contact, trusted sender, checked or unknown sender. A message from a contact is always delivered, with a warning if it links to a known scam website.
- **Trusted list.** Bundled senders and websites, plus the ones the user adds.
- **Links.** Links from contacts and trusted senders can open after the user confirms the website.
- **Reports.** The user can report a website. Only the website name is sent, after the user confirms it.
- **List updates.** The release APK downloads signed updates of the scam websites and trusted senders.
- **Everyday messaging.** Read, write, reply and retry failed messages, receive picture messages (MMS), and search conversations and contacts, in large right-to-left text. The app is in Hebrew or Arabic, following the phone's language. Other languages get Hebrew.

### Known limits

- The filter can miss scams or hide legitimate messages. In the team's 54-message Android test it blocked 22 of 23 unsafe messages. Check the spam folder from time to time.
- The app cannot send pictures.
- The automatic online check of websites is off in the release.
- A number that ends with the same digits as a contact's can be mistaken for that contact ([#222](https://github.com/scamurai/scamurai/issues/222)).
- A protected screen can show briefly when returning to the app ([#190](https://github.com/scamurai/scamurai/issues/190)).
- A forgotten PIN cannot be recovered.

## Install the APK

You need a phone with Android 10 (API 29) or later and USB debugging, or an Android emulator with SMS support. Use a test phone, because SafeSMS takes over as the default SMS app. Install [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools) and add its directory to your `PATH`. On a phone, accept the computer's USB debugging prompt.

1. Download `Scamurai.apk`, `SHA256SUMS` and `BUILD_INFO.txt` from the [v0.2.0 release](https://github.com/scamurai/scamurai/releases/tag/v0.2.0) into one folder.
2. Run these commands in that folder. Take your device's serial from `adb devices -l`. The example uses one emulator.

   ```sh
   shasum -a 256 -c SHA256SUMS
   adb devices -l
   export ANDROID_SERIAL=emulator-5554
   adb install Scamurai.apk
   adb shell am start -W -n com.technion.scamurai/.MainActivity
   ```

On Linux and in Git Bash, `sha256sum -c SHA256SUMS` also works. You can also open the APK from the phone's file manager if installation from that source is allowed.

Version 0.1 (`com.safesms.app`) is a separate app: Android installs 0.2.0 next to it, so uninstall the old one. If `com.technion.scamurai` is already installed from your own build, its signing key differs, and Android refuses the update. Uninstall it first, which deletes its settings and hidden messages.

## Set up SafeSMS

1. Open **SafeSMS** and tap **התחילו** (Hebrew) or **ابدأ** (Arabic).
2. Choose **SafeSMS**, then tap **Set as default**. The default SMS role grants the SMS permissions.
3. Allow **Contacts** and **Notifications** if Android asks. It may grant them with the role. Without Contacts, the app cannot recognise contacts and *Only people I know* does not hide anyone. SafeSMS then moves scams already on the phone to the spam folder.
4. Choose a protection mode:

   | Mode | Hebrew | Arabic |
   |---|---|---|
   | Only people I know | רק מאנשים שאני מכיר | فقط من أشخاص أعرفهم |
   | Filter for me | סננו בשבילי | أخفِ الرسائل المشبوهة |

5. The first time you open Settings or the messages blocked as scam, choose a 4-digit PIN. Write it down.

To change the mode later, open **Settings** (הגדרות / الإعدادات). If you dismissed Android's dialog, tap the setup button again or use **Settings → Apps → Default apps → SMS app** on the phone. Restore the previous SMS app when you finish on a shared device.

See [Android setup prompts](docs/android-prompts.md) for the permissions, and the [large-print guide](docs/guide/README.md) in Hebrew and Arabic for users.

## Demonstrate the app

Finish setup with **Filter for me**. The demo works offline: turn off Wi-Fi and mobile data in the emulator and leave its cellular radio on. Save **Demo Contact** with number `15555215574` in Android Contacts.

| Scenario | Action | Expected result |
|---|---|---|
| Ordinary SMS | `adb emu sms send 15555215572 "Your appointment is at 10."` | The message is in the inbox and a notification appears. |
| Blocked SMS | `adb emu sms send 15555215573 "Check https://il-post-delivery.example/"` | Nothing in the inbox or the notifications. The message is in the spam folder, under blocked as scam. The reserved example domain is on the bundled list. |
| Saved contact | `adb emu sms send 15555215574 "Check https://il-post-delivery.example/"` | The message arrives from **Demo Contact** with a warning about a known scam website. |
| Return a message | Open the spam folder, then the messages blocked as scam. Choose a PIN, open the message and tap **החזירו להודעות** / **أعدها إلى الرسائل**. | The message moves to the inbox, at the time it was received. |
| Only people I know | Change the mode in Settings, then `adb emu sms send 15555215575 "See you at 5."` | No notification. The message is in the spam folder, under unknown senders. |
| Reply | Type a reply in a conversation and tap Send. | The reply appears in the conversation. Delivery needs two phones with SIM cards. |

`adb logcat -d -s SafeSMS` shows the filter's verdicts. See the [senior usability test script](docs/senior-test.md) for testing with users.

## Build and run from source

You need Git, [Flutter 3.44.0 stable](https://docs.flutter.dev/install/archive) with Dart 3.12.0, and JDK 17 or newer (releases use JDK 21). Follow [Flutter's Android setup guide](https://docs.flutter.dev/platform-integration/android/setup) and install these with Android Studio's SDK Manager:

- Android SDK Platform 36 and SDK Build-Tools 36.0.0
- Android SDK Platform-Tools and Android SDK Command-line Tools
- Android NDK (Side by side) `28.2.13676358`
- Android Emulator and a system image with SMS support, if you use an emulator

Accept the Android SDK terms there. If Flutter does not find the SDK, set `ANDROID_HOME` to the location that Android Studio shows. Put Flutter's `bin` and the SDK's `platform-tools` on your `PATH`. The first build downloads its dependencies and takes several minutes.

```sh
git clone --branch v0.2.0 https://github.com/scamurai/scamurai.git
cd scamurai
flutter doctor
flutter pub get
flutter run -d "$ANDROID_SERIAL"
```

Leave out `--branch v0.2.0` to get the current development code. To try the screens with sample messages instead of the phone's, add `--dart-define=FAKE_SMS=true` to `flutter run`.

Build an APK that you can install without the team's signing key:

```sh
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

These builds filter offline. Reports and list updates need the server addresses in the [release guide](docs/sprint-1-release.md#build-and-verify). `flutter build apk --release` also needs the team's upload key and stops without it.

### Checks

CI runs these on every pull request:

```sh
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
npm --prefix server ci --ignore-scripts
npm --prefix server test
```

The **Device test** workflow also starts an Android 14 emulator, makes SafeSMS the default SMS app, sends `test/data/sms_dataset.json` with the app closed, and fails if a blocked scam is still visible. Its report is on the run's summary page. To run it on your own emulator:

```sh
flutter build apk --debug
bash tool/ci_device_test.sh
```

## Repository layout

| Folder | What |
|---|---|
| [`lib/filter/`](lib/filter/README.md) | Rules, link checks, trust and protection modes |
| [`lib/sms/`](lib/sms/README.md) | Receiving, storing and sending messages, hidden messages, reports |
| `lib/lists/` | Signed updates of the scam and trusted lists |
| [`lib/setup/`](lib/setup/README.md), [`lib/contacts/`](lib/contacts/README.md) | Default SMS role, PIN, contacts |
| [`lib/ui/`](lib/ui/README.md) | Screens, theme and texts |
| `android/` | Kotlin host and native receivers |
| [`server/`](server/README.md) | Cloudflare Worker for website checks, reports and [signed lists](server/signed-lists.md) |
| `test/`, `tool/` | Tests and fixtures, device test and release scripts |
| [`docs/`](docs/README.md) | Test plans, release guides and the [user guide](docs/guide/README.md) |

## GitFlow

- `develop` is the integration branch. Branch `feature/<issue>-<title>` and `bugfix/<issue>-<title>` from it and open PRs back into it.
- For a release, branch `release/<version>` from `develop`, set the version in `pubspec.yaml`, open a reviewed PR into `master`, then merge the release changes back into `develop`.
- Branch a live `hotfix/<issue>-<title>` from `master` and merge it back into both permanent branches.
- Push the tag `v<version>` on the `master` history. The [Release APK workflow](docs/tagged-apk.md) then builds, signs, tests and publishes the APK. Never move a published tag.
- Use issue references, Conventional Commits, green CI and an approving review.

AI coding agents and the people running them follow [AGENTS.md](AGENTS.md). Approved work is on [the backlog](https://github.com/orgs/scamurai/projects/2/views/1) (team members only). See the [release guide](docs/sprint-1-release.md) for signing and Play Internal Testing.

## License

Scamurai’s original software and associated documentation are available under the [MIT License](LICENSE). Copyright (c) 2026 Technion Research and Development Foundation Ltd. Third-party software and assets retain their upstream terms. See [THIRD_PARTY.md](THIRD_PARTY.md) and the notices supplied with the APK.
