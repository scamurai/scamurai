# Scamurai · SafeSMS

Scamurai is an Android SMS app for older adults. It helps users avoid fraud and phishing by screening incoming texts before they reach the inbox. The Sprint 0 MVP appears as **SafeSMS** on Android.

For the current Android package, test builds, and Play Internal Testing preparation, see the [Sprint 1 release guide](docs/sprint-1-release.md).

## Android MVP 0.1.0+1

- Guided setup makes SafeSMS the default SMS app.
- Bundled offline rules screen incoming SMS from unknown senders. Safe texts reach the inbox and can trigger a notification. Texts classified as suspicious or malicious stay out of the Android SMS inbox and notifications.
- The app shows a large-text, right-to-left inbox and conversations in Hebrew or Arabic. Other device languages default to Hebrew.
- Users can open conversations, compose and reply to SMS, see failed sends, and retry.
- Saved contacts can be searched by name or number. With Contacts access, their messages pass the filter and show a **Known contact** label.

The filter uses the bundled rules and blocklist. It can miss scams or flag legitimate messages. The MVP covers regular SMS. It has no online reputation check, MMS handling, or blocked-message recovery screen.

## Install the submission APK

1. Open the [v0.1.1 GitHub release](https://github.com/scamurai/scamurai/releases/tag/v0.1.1) and unpack the submission ZIP. It contains the APK, `BUILD_INFO.txt`, `SHA256SUMS`, the [license](LICENSE), and third-party notices. The v0.1.1 documentation release uses the verified SafeSMS 0.1.0+1 APK from v0.1.0. The build record identifies the original APK source commit.
2. Use an Android 10 (API 29) or later phone with USB debugging enabled, or a running Android emulator with SMS support. Install [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools) and add its directory to your `PATH`. On a phone, accept the computer’s USB debugging prompt.
3. Run the following commands from the downloaded package directory. Select your target serial from `adb devices -l`. The example uses a single emulator.

   ```sh
   shasum -a 256 -c SHA256SUMS
   adb devices -l
   export ANDROID_SERIAL=emulator-5554
   adb -s "$ANDROID_SERIAL" install scamurai-0.1.0+1.apk
   adb -s "$ANDROID_SERIAL" shell am start -W -n com.safesms.app/.MainActivity
   ```

   `sha256sum -c SHA256SUMS` is an alternative on Linux. Android also lets you open the APK from a file manager if installation from that source is allowed. If an existing test installation uses a different signing key, use a fresh emulator or test device. The course APK uses Android debug signing.

## Set up SafeSMS

1. Open **SafeSMS** and tap **התחילו** (Hebrew) or **ابدأ** (Arabic).
2. Choose **SafeSMS**, then tap **Set as default**. The default SMS role grants the SMS permissions.
3. Allow **Contacts** for search, names, and saved-contact filtering. Allow **Notifications** for safe-message notifications on Android 13 or later. Android may grant these with the role or show separate prompts. If needed, check **Settings → Apps → SafeSMS → Permissions**.
4. If the role dialog was dismissed, retry from the setup screen or use **Settings → Apps → Default apps → SMS app**. Restore the previous default SMS app when finished on a shared device.

See [Android setup prompts](docs/android-prompts.md) for permission behavior.

## Build and run from source

You need access to the private GitHub repository, Git, [Flutter 3.44.0 stable](https://docs.flutter.dev/install/archive) with Dart 3.12.0, and a JDK 17 or newer. This build was verified with JDK 21. Follow [Flutter’s Android setup guide](https://docs.flutter.dev/platform-integration/android/setup) to install Android Studio and use its SDK Manager to install:

- Android SDK Platform 36 and SDK Build-Tools 36.0.0
- Android SDK Platform-Tools and Android SDK Command-line Tools
- Android NDK (Side by side) `28.2.13676358`
- Android Emulator and a system image with SMS support if using an emulator. The verification used an Android 14 (API 34) Google APIs image.

Accept the Android SDK terms when installing the packages in Android Studio. Use the Android SDK location shown in Android Studio for `ANDROID_HOME` if Flutter does not detect it. Put Flutter’s `bin` and the SDK’s `platform-tools` on your `PATH`. An internet connection is needed on the first source build to fetch Dart and Gradle dependencies. Flutter generates the project-local Gradle wrapper and `local.properties`.

```sh
git clone --branch v0.1.1 https://github.com/scamurai/scamurai.git
cd scamurai
git rev-parse HEAD
flutter --version
flutter doctor --android-licenses
flutter doctor
flutter devices
flutter pub get
```

Recent Android command-line tools may say that `--licenses` is no longer needed while Flutter 3.44.0 reports license status as unknown. This combination built successfully with the SDK packages and licenses installed. If Gradle reports an unaccepted license for a required package, use Android Studio’s SDK Manager to install that package and accept its terms. Xcode and CocoaPods checks apply to other platforms.

The clone command pins the checkout to the published `v0.1.1` tag. The documentation revision and the original APK source commit are recorded separately in `BUILD_INFO.txt`. Start your Android target and select its serial as in the APK instructions, then run the command below.

```sh
flutter run -d "$ANDROID_SERIAL"
```

Allow several minutes for the first Gradle build. Press `q` to exit the run session. Build a standalone APK or run the same checks as CI from the repository root:

```sh
flutter build apk --release
adb -s "$ANDROID_SERIAL" install -r build/app/outputs/flutter-apk/app-release.apk
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

The **Device test** workflow also runs on every commit: it starts an Android 14 emulator, makes SafeSMS the default SMS app, sends `test/data/sms_dataset.json` with the app closed, and fails if a blocked scam is still visible. Its report (leaks, filter misses and the 1-second timing) is on the run's summary page. Run it against your own emulator with:

```sh
flutter build apk --debug
bash tool/ci_device_test.sh
```

## Demonstrate the MVP

Finish setup and grant Contacts and Notifications first. For the offline demo, turn off Wi-Fi and mobile data in the emulator while leaving its cellular radio on. Save **Demo Contact** with number `15555215574` in Android Contacts, then open SafeSMS.

| Scenario | Action | Expected result |
|---|---|---|
| Legitimate SMS | `adb -s "$ANDROID_SERIAL" emu sms send 15555215572 "Your appointment is at 10."` | The inbox shows the text. A notification appears when enabled. Tap the inbox row to open the conversation. |
| Blocked SMS | `adb -s "$ANDROID_SERIAL" emu sms send 15555215573 "Check https://il-post-delivery.example/"` | Neither the inbox nor notifications show the text. The reserved example domain matches the bundled blocklist. |
| Saved contact | `adb -s "$ANDROID_SERIAL" emu sms send 15555215574 "Check https://il-post-delivery.example/"` | The text arrives with **Demo Contact** and the Known contact label. Start a new message and search for **Demo Contact** to find the same contact. |
| Send and reply | In a conversation, type a reply and tap Send. Use **New message** to compose to a second test SMS number. | The outgoing messages appear in the conversation. On two SMS-capable phones, confirm receipt on the other phone in both directions. |

`adb -s "$ANDROID_SERIAL" logcat -d -s SafeSMS` shows the filter verdicts. The emulator command injects incoming SMS and works without a SIM. A physical-device carrier test covers actual recipient delivery. See the [senior usability test script](docs/senior-test.md) for separate manual validation.

## Repository layout and GitFlow

- `lib/filter/` contains the rules, link matching, and filter interface.
- `lib/sms/`, `lib/setup/`, and `lib/contacts/` connect the app to Android.
- `lib/ui/` contains the inbox, conversations, and guided setup.
- `android/` contains the Kotlin host and native SMS receivers. `test/` contains the automated tests and fixtures.

Use `develop` for integration. Branch `feature/<issue>-<title>` and `bugfix/<issue>-<title>` from `develop` and open PRs back into it. Branch `release/<version>` from `develop`, open a reviewed PR into `master`, then merge the release changes back into `develop`. Branch live `hotfix/<issue>-<title>` from `master` and merge back into both permanent branches. Tag approved releases `v<version>` on the release history. Use issue references, Conventional Commits, green CI, and an approving review. AI coding agents and the people running them follow [AGENTS.md](AGENTS.md). Keep approved work on [the backlog](https://github.com/orgs/scamurai/projects/2/views/1) and use the [MVP milestone](https://github.com/scamurai/scamurai/milestone/1) for submission evidence.

## License

Scamurai’s original software and associated documentation are available under the [MIT License](LICENSE). Copyright (c) 2026 Technion Research and Development Foundation Ltd. Third-party software and assets retain their upstream terms. See [THIRD_PARTY.md](THIRD_PARTY.md) and the notices supplied with the APK.
