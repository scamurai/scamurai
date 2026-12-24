# Signed list updates

The app can refresh scam domains and trusted senders without reinstalling.
The Worker receives a plain `GET /lists/v1` with no query or request body.
Incoming SMS checks only read local files. They never wait for a download.

## Publish a change

1. Edit the reviewed data in `lib/filter/data/blocked_domains.json` or
   `lib/filter/data/trusted_senders.json`. Preserve the source information.
   The signer rejects URLs and domains that would block trusted websites.
2. Increase the integer in `lib/lists/version.json` in the same change.
   Write it as plain decimal digits, for example `2`. Android reads this
   file as an integer when the app starts. Both lists share this version.
   To undo a mistake, restore the old entries and publish them with a
   **higher** version. If a test build also enables `REPUTATION_ENDPOINT`,
   redeploy the corrected data for `/check` too. That separate service uses
   the blocklist from its deployment.
3. After review and merge into `develop`, run **Publish signed list** manually
   on `develop` to test against the staging Worker. Use a staging build with
   an earlier list version to check the update.
4. On `master`, a change to either source file or the version triggers
   production publication. Running the workflow manually on `master` also
   publishes the reviewed version. Retrying the exact same file is safe.
   A changed file at the same version or an older version gets HTTP 409.
   After each successful upload, the workflow downloads the public file
   and checks every byte against the signed copy. If this check fails,
   inspect the GET response and the current version before retrying.

## Configure each environment once

Use separate Workers and Ed25519 keys. Restrict each Actions environment
to the branch shown and store its private `LIST_SIGNING_KEY` there. Keep
the four public settings in [repository variables](https://docs.github.com/en/actions/reference/workflows-and-actions/contexts#vars-context)
so Android release tags can read the production settings. Avoid environment
overrides. A missing setting stops publication.

| Branch | Environment | Public key variable | Full HTTPS URL variable |
| --- | --- | --- | --- |
| `develop` | `list-staging` | `LIST_STAGING_PUBLIC_KEY` | `LIST_STAGING_ENDPOINT` |
| `master` | `list-production` | `LIST_PUBLIC_KEY` | `LIST_ENDPOINT` |

### Create the signing key

For first setup only, use a private Bash terminal with OpenSSL 3 and GitHub
CLI. Start with staging. Repeat with `target=production` for the release.
Check for an existing key first. Changing it requires updating installed
apps. The Android upload keystore is separate.

```bash
target=staging
(
  set +ax
  set -Ceuo pipefail
  umask 077
  backup="$HOME/scamurai-list-$target.p8"
  openssl genpkey -algorithm ED25519 |
    openssl pkcs8 -topk8 -v2 aes-256-cbc -iter 1000000 > "$backup"
  public_key=$(openssl pkey -in "$backup" -pubout -outform DER |
    tail -c 32 | openssl base64 -A)
  unset private_key
  private_key=$(openssl pkey -in "$backup")
  [[ "$private_key" == '-----BEGIN PRIVATE KEY-----'* ]] || exit 1
  printf '%s\n' "$private_key" |
    gh secret set LIST_SIGNING_KEY --env "list-$target" --repo scamurai/scamurai
  unset private_key
  printf 'Public key for %s: %s\n' "$target" "$public_key"
)
```

Enter a strong unique passphrase at the OpenSSL prompts. Only the
[encrypted PKCS#8 backup](https://docs.openssl.org/3.5/man1/openssl-pkcs8/)
is written to disk. The subshell checks decryption before piping the
in-memory PEM to [`gh secret set`](https://cli.github.com/manual/gh_secret_set)
over stdin.
Transfer the single encrypted production backup privately to the product
owner and share the passphrase separately through the team's password
manager. Once the owner verifies the public key, remove your local copy.
Keep private material out of Git, chat, logs, the app and the Worker.

### Deploy the Worker

Save the printed public key (32 bytes in padded base64) in the matching
repository variable. From the reviewed checkout, follow the
[Worker login instructions](README.md) and verify the account. Set `worker`
to the dedicated staging name below or `scamurai-link-reputation` for
production. Deploying applies the `v2` migration that creates `ListStore`.
At the final prompt paste only that Worker's **public** key. Using a
[Worker secret binding](https://developers.cloudflare.com/workers/configuration/secrets/)
keeps the value across code deployments.

```sh
worker=scamurai-link-reputation-staging
npm --prefix server ci --ignore-scripts
npx wrangler@4.173.1 deploy --config server/wrangler.toml --name "$worker"
npx wrangler@4.173.1 secret put LIST_PUBLIC_KEY --config server/wrangler.toml --name "$worker"
```

Save the deployed HTTPS URL with `/lists/v1` appended in the corresponding
endpoint repository variable. Check that GET returns 404 before the first
publication (503 means the key or binding is missing). Run **Publish signed
list** on the matching branch and verify GET returns 200 before building.
Use the [release commands](../docs/sprint-1-release.md) for production.
For the emulator, use the staging settings.

```bash
(
  set -eu
  key=$(gh variable get LIST_STAGING_PUBLIC_KEY --repo scamurai/scamurai)
  url=$(gh variable get LIST_STAGING_ENDPOINT --repo scamurai/scamurai)
  flutter run --dart-define="LIST_PUBLIC_KEY=${key:?}" --dart-define="LIST_ENDPOINT=${url:?}"
)
```

The APK pins the verification key at build time. Builds without these settings
use the bundled lists. A debug build also accepts a loopback HTTP URL for
local emulator tests through `adb reverse`.

## Check the update

The Worker accepts a signed file via `PUT /lists/v1` and returns it unchanged
via GET. The envelope contains base64 `payload` and `signature`. The signature
covers the exact UTF-8 JSON bytes of `version`, `blockedDomains` and
`trustedSenders`. The file is limited to 256 KiB. The phone verifies the file
and accepts only versions above both its bundled and installed versions.
A failed download or signature check leaves the working list in place.
The phone keeps its existing text rules, trusted websites and personal entries.

Run `npm --prefix server test` and `flutter test test/lists` locally. For a
live test, use a debug build on a dedicated Android emulator set as the
default SMS app in filter mode. Send the first SMS before adding
`signed-scam.example` to the staging list. Publish the updated staging list,
then run the hourly job and send the second SMS without reinstalling.

```sh
adb emu sms send 0500000666 'before https://signed-scam.example/x'
# Publish the next staging version here.
adb shell cmd jobscheduler run -f com.technion.scamurai 6601
# Wait for the job to finish before sending the next message.
adb emu sms send 0500000666 'after https://signed-scam.example/x'
```

The first SMS should reach the inbox. The second should appear only in
Blocked as scam. A saved contact's message stays in the inbox and gains a
warning when the updated list includes its link.

Reopen the app after the update. The inbox scan should move the first SMS
from the unknown sender to Blocked as scam. Reopen again with the same
domains to confirm that the app skips the scan. A change to trusted senders
alone should also skip it.

Job 6600 checks at startup and job 6601 requests an hourly refresh. Android
may defer these jobs when connectivity or power is limited.
