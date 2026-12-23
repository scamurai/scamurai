# Release an Android APK from a Git tag

The [Release APK workflow](../.github/workflows/release-apk.yml) builds one
universal APK for the GitHub release. Play Console uploads remain separate.
The Git tag names the release. `BUILD_INFO.txt` records the source commit,
Android version name and code from the APK, Flutter version and signer.

## One-time setup

1. After review, protect `v*` tags against unauthorized creation, updates and
   deletion. In repository settings create the [Actions environment](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)
   `android-release`. Allow only tags matching `v*`, and require a release
   maintainer to review the tagged commit before releasing the secrets.
2. Once the team confirms [the signing handoff](https://github.com/scamurai/scamurai/issues/128#issuecomment-7956011882),
   the upload-key holder adds the following **environment secrets**. Use the
   existing JKS from [PR #90](https://github.com/scamurai/scamurai/pull/90)
   with alias `scamurai`. Keep the keystore and passwords out of chat,
   source control, logs and PRs.

   | Secret | Value |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | Base64 of the original binary upload JKS |
   | `ANDROID_STORE_PASSWORD` | Keystore password |
   | `ANDROID_KEY_PASSWORD` | Password for the `scamurai` entry, even if identical |

   Use a private terminal on the key holder's machine. Verify the SHA-256
   fingerprint against [the pinned certificate](../tool/release/prepare_signing.py)
   first. The last two commands prompt for the passwords.

   ```bash
   (
     set +x
     set -euo pipefail
     file="$HOME/.android/scamurai-signing/scamurai-upload-key.jks"
     keytool -list -v -keystore "$file" -storetype JKS -alias scamurai
     # Continue only if the fingerprint matches PR #90.
     read -r -p "Fingerprint matches PR #90? Type yes to continue. " verified
     [[ "$verified" = yes ]] || exit 1
     target=(--repo scamurai/scamurai --env android-release)
     openssl base64 -A -in "$file" | gh secret set ANDROID_KEYSTORE_BASE64 "${target[@]}"
     gh secret set ANDROID_STORE_PASSWORD "${target[@]}"
     gh secret set ANDROID_KEY_PASSWORD "${target[@]}"
   )
   ```

3. Once #66 is part of the tagged code, configure the public **repository
   variables** `LIST_ENDPOINT` and `LIST_PUBLIC_KEY` and verify the Worker
   serves a signed list before tagging. Follow `server/signed-lists.md` in
   that checkout. Keep the private list key in the list workflow's environment.
   The APK enables user-confirmed reports. Automatic hostname checks stay off.

## Publish and verify

Follow the [release branch process](../README.md#repository-layout-and-gitflow) and push a new
`v<version>` tag on the reviewed `master` history. Verify the release commit
before approving the environment. The build verifies the upload certificate
and the resulting APK, then removes its local signing files. A separate job
checks the hashes, installs the APK on Android 14 and looks for a rendered
button in the foreground app. Only the final job can publish. It checks that
the tag still points to the same commit and compares the three downloaded
release files byte for byte with the tested files.

Record the tag, Actions run and release URL on the issue. If a run fails,
inspect the failing step and check whether a release already exists before
retrying. Never move a published tag. To repeat the install test on a clean
emulator, select it with `ANDROID_SERIAL` and run from the checkout.

```bash
(
  set -eu
  out=$(mktemp -d)
  gh release download "${TAG:?Set TAG to the published version}" --repo scamurai/scamurai --dir "$out"
  (cd "$out" && shasum -a 256 -c SHA256SUMS)
  RUNNER_TEMP="$out" bash tool/release/smoke.sh "$out/Scamurai.apk"
)
```

For local checks without release credentials, run
`python3 -B -m unittest discover -s tool/release -v`. These tests generate a
disposable keystore and exercise both rejection and success paths.
