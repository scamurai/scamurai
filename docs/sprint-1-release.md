# Scamurai Sprint 1 Internal Testing

Use the Technion course Play Console account and the Internal Testing track for `com.technion.scamurai`. The proposed release name is `Scamurai_v1.0.0`. Check App Bundle Explorer before using version code `1`. If the app already has an uploaded artifact, use a code higher than the codes already used for that package. The Sprint 0 APK uses `com.safesms.app` and Android treats it as a separate app.

The published MVP is documented in the repository README. For current sources, use Flutter `3.44.0` and its bundled Dart `3.12.0`, Android Studio’s bundled JDK 21, SDK Platform 36, Build-Tools 36.0.0, and the side-by-side NDK `28.2.13676358`. Use the installed SDK’s Android SDK Manager for missing packages and review the Android SDK terms there. With no signing configuration, `flutter run` and `flutter build apk --debug` use normal debug signing.

For a GitHub release from a version tag, use the [tagged APK workflow](tagged-apk.md).
It uses the same upload certificate and verifies the APK on an emulator.

## Create or locate the upload key

Check **App integrity** on the app in Play Console first. If an upload certificate is registered, locate the original keystore and compare its certificate fingerprint. If the original key is unavailable, ask the course account owner about the Play upload-key reset process. If there is no registered upload key, run the following in your own macOS terminal. `keytool` prompts for the keystore password and optionally a separate key password. Enter both at the prompts with terminal echo disabled by `keytool`. Press Return at the key-password prompt if you choose to reuse the store password.

```sh
keytool_bin='/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool'
key_dir="$HOME/.android/scamurai-signing"
key_file="$key_dir/scamurai-upload-key.jks"
(
  umask 077
  mkdir -p "$key_dir" || exit 1
  chmod 700 "$key_dir" || exit 1
  if [ -e "$key_file" ] || [ -L "$key_file" ]; then
    printf '%s\n' 'Keystore already exists. Verify its certificate before proceeding.' >&2
    exit 1
  fi
  "$keytool_bin" -genkeypair -keystore "$key_file" -storetype JKS \
    -alias scamurai -keyalg RSA -keysize 2048 -validity 10000
)
```

Record the SHA-256 fingerprint from the local upload certificate. This fingerprint is public. Google Play signs the APKs that testers download with its app signing key, whose certificate can differ from your upload certificate.

```sh
"$keytool_bin" -list -v -keystore "$key_file" -alias scamurai
```

## Configure local Gradle signing

From the repository root, run the following in your own terminal to create `android/key.properties` with owner-only access. It prompts privately for both passwords and refuses to replace an existing file. If you received the authorized keystore from the team, set `key_file` to its local path first. Existing local files can be updated privately on your own machine.

```sh
python3 - "$key_file" <<'PY'
from getpass import getpass
from pathlib import Path
import os
import sys

keystore = Path(sys.argv[1]).resolve(strict=True)
properties = Path('android/key.properties')
if properties.exists() or properties.is_symlink():
    sys.exit('android/key.properties already exists.')
with open('/dev/tty', 'w', encoding='utf-8') as terminal:
    store_password = getpass('Keystore password: ', stream=terminal)
    key_password = getpass('Key password (Enter if same): ', stream=terminal)
if not store_password:
    sys.exit('A keystore password is required.')

def escape(value):
    return (value.replace('\\', '\\\\').replace(' ', '\\ ').replace('\t', '\\t')
                 .replace('\n', '\\n').replace('\r', '\\r').replace('\f', '\\f'))

values = {
    'storeFile': str(keystore),
    'keyAlias': 'scamurai',
    'storePassword': store_password,
    'keyPassword': key_password or store_password,
}
fd = os.open(properties, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
with os.fdopen(fd, 'w', encoding='utf-8') as output:
    for name, value in values.items():
        output.write(f'{name}={escape(value)}\n')
PY
git check-ignore android/key.properties android/scamurai-upload-key.jks
```

Keep an encrypted backup in team-approved, access-controlled storage. Store the passwords separately in the team’s password manager and limit access to authorized release maintainers. Share the certificate fingerprint for verification and distribute the keystore itself through the approved secure store. Each maintainer should create their own local `key.properties`. Keep the keystore and passwords out of Git, chat, and email. Verify a backup by comparing its public fingerprint before relying on it.

## Build and verify

Run with the exact Flutter version used in CI. Signing requires `android/key.properties`. A release build with missing signing configuration fails during the release build tasks.
Complete [signed list setup](../server/signed-lists.md) and verify the first
production publication before building. Use the same two public repository
variables for release tags, local APKs and Play bundles.

```bash
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
(
  set -eu
  key=$(gh variable get LIST_PUBLIC_KEY --repo scamurai/scamurai)
  url=$(gh variable get LIST_ENDPOINT --repo scamurai/scamurai)
  flags=(
    --dart-define=REPORT_ENDPOINT=https://scamurai-link-reputation.scamurai-project.workers.dev
    --dart-define="LIST_PUBLIC_KEY=${key:?}"
    --dart-define="LIST_ENDPOINT=${url:?}"
  )
  flutter build apk --release "${flags[@]}"
  flutter build appbundle --release "${flags[@]}"
)
```

`REPORT_ENDPOINT` lets users report a website. It sends nothing until the user confirms the name.
It also lets the mini browser ask about each website a link passes through,
after the user says yes to opening the link. Only the website's name is sent.

Keep `REPUTATION_ENDPOINT` unset. It enables automatic checks of incoming
messages. Signed list downloads run independently and send no message data.

- Course APK lives at `build/app/outputs/flutter-apk/app-release.apk`. Check `aapt dump badging` and `apksigner verify --verbose --print-certs` from the SDK Build-Tools.
- Play bundle lives at `build/app/outputs/bundle/release/app-release.aab`. Check `bundletool validate`, `bundletool dump manifest`, `jarsigner -verify`, and `keytool -printcert -jarfile`. Verify both artifacts against the upload certificate, `com.technion.scamurai`, the approved version, minimum SDK 29, and target SDK 36. Check the bundle and its native libraries for 16 KB support. [Android page-size checks](https://developer.android.com/guide/practices/page-sizes)
- Use the existing emulator injection script for foreground and background filtering on a debug install. On a SIM-equipped test phone, verify granting and losing the default SMS role, ordinary and multipart SMS send and receive, blocked versus safe incoming SMS with the app open and closed, and notification taps. Verify the approved AAB through the course’s Internal Testing track after upload is approved. [Course tester instructions](https://webcourse.cs.technion.ac.il/02360271/Winter2026-2027/)

## SMS permissions and default role

Scamurai requests `READ_SMS`, `SEND_SMS`, `RECEIVE_SMS`, `RECEIVE_MMS`, and `RECEIVE_WAP_PUSH` for its intended default SMS role. It asks Android for the role before requesting optional Contacts and Notifications access. The Play listing and any restricted-permissions declaration should describe Scamurai’s actual SMS sending, receiving, and filtering behavior. Play Console can request a declaration for Internal Testing. [Permitted SMS uses](https://support.google.com/googleplay/android-developer/answer/10208820?hl=en) · [Play declaration process](https://support.google.com/googleplay/android-developer/answer/9214102)

| Review risk | Current behavior | Candidate fix for separate approval |
| --- | --- | --- |
| Losing the default SMS role | The UI checks the role on resume. Native SMS operations lack an explicit per-operation role check. | Verify role loss while the UI is open and during queued work. Add native role checks at sensitive operation boundaries if required, including the background path. |
| `SENDTO` handling | The activity advertises the intent but handles notification intents only. | Route validated `sms:` and `smsto:` recipients and message drafts to compose. Keep sending user-initiated. |
| Incoming MMS | The receiver logs that the MMS was ignored. | Confirm how the course and Play expect MMS to behave for this release. Real support requires a receive and display flow and carrier testing. |
| Respond via message | The protected service exits without sending. | Route the phone app’s user-initiated reply through the existing SMS send path and verify on a SIM-equipped device. |

Android backup rules exclude the app-private `blocked_sms.jsonl` file from cloud backup and Android-to-Android transfer. In the original version-code-1 bundle, clearing app storage or uninstalling removed the records. In current source builds, the SMS background engine also deletes readable records 30 days after they were hidden, when it starts. For older records without a hidden date, the 30 days start on the first cleanup after updating.

Review the [Privacy Policy draft](privacy-policy-draft.md) and [Terms of Service draft](terms-of-service-draft.md) before connecting final legal text to About and Play Console. The launcher still uses the stock Flutter icon. Confirm the team’s artwork and prepare the Play listing icon, feature graphic, and screenshots before the listing is published. [Play listing asset requirements](https://support.google.com/googleplay/android-developer/answer/9866151)
