# Agent instructions

These rules apply to every AI coding agent that works in this repository, and to
the person running it. The developers do not read the code or the reviews, so
the checks below are the only ones the work gets. Follow all of them on every
task. GitHub does not enforce them; you do.

## Issues

- Work only on a GitHub issue. One issue, one branch, one PR.
- Before starting, assign the developer you work for to the issue.
- The issue's "Done when" list is the specification. Do not guess a product
  decision that it leaves open: stop and ask the developer.
- Branch `feature/<issue>-<title>` or `bugfix/<issue>-<title>` from `develop`.
- Start the PR description with `Closes #<issue>`. After the PR is merged,
  confirm the issue is closed, and close it if it is still open.
- For release and hotfix branches, follow the GitFlow section of `README.md`.

## Before opening a PR

- Run `dart format .`, `flutter analyze` and `flutter test`. All must pass.
- If the change touches `server/`, also run `npm ci --ignore-scripts` and
  `npm test` in that folder.
- If the change touches receiving SMS, also run `flutter build apk --debug` and
  then `bash tool/ci_device_test.sh` on an emulator. The script installs the
  APK that is already built, so without a new build it tests old code.
- Live test the change yourself: run the app on an emulator and use the
  changed feature the way a user would. Tests passing is not a live test, and
  the developer does not do it for you.
- Put proof of the live test in the PR: a screenshot or a short recording of
  the feature working, and the commands that sent the test SMS. For a change
  with no screen, such as the server, paste the commands and their output.
  A sentence saying it was tested is not proof.
- Write in the PR what you ran, what you tried in the live test and what
  happened.
- If an emulator cannot show the feature, for example receiving MMS, say so
  in the PR and ask the developer to live test it on a real phone. Their
  result goes in the PR as the proof.
- Assign a reviewer on the PR: a different person from the author.

## Reviewing a PR

- Post your findings as a GitHub review on the PR, not as a chat message.
- Live test the PR's branch yourself before approving: run the app on your
  own emulator and check that the feature works as the issue's "Done when"
  list says. Write in the review what you tried and what happened, and add
  your own proof. The author's proof does not count as yours.
- Approve only when the checks are green, your live test passed, and every
  finding is fixed or answered. Otherwise request changes.

## Merging

- Never merge your own PR.
- Merge only after another person's account has posted an approving GitHub
  review, the author and the reviewer have both live tested and shown proof,
  and CI is green.
- Never merge a change that has not been live tested, however small. The one
  exception is a PR that changes only documents (`.md` files): it has nothing to
  run, so instead of live testing, the author and the reviewer each check its
  facts, commands and links and write in the PR what they checked.

## UI theme

- Dev D owns the app's look. Every screen takes its colours, text sizes,
  spacing and components from `lib/ui/theme.dart` and `lib/ui/widgets.dart`.
- Do not set a colour, font or size directly in a screen.
- Do not change those two files unless you work for Dev D. If a component is
  missing, ask Dev D to add it.

## Files and lanes

- Stay in the files of your developer's lane. To change a file another lane
  owns, ask its owner first.

  | Lane | Files |
  | --- | --- |
  | Dev A, trust and modes | Trust logic and rules in `lib/filter/`, `lib/sms/incoming_sms_handler.dart`, the mode choice and settings screens |
  | Dev B, messages and recovery | `lib/sms/hidden_store.dart`, the spam folder screens, `android/app/src/main/kotlin/**/receive/` |
  | Dev C, server, lists and releases | `server/`, `lib/filter/reputation_filter.dart`, list download, `.github/workflows/` |
  | Dev D, UI and theme | `lib/ui/theme.dart`, `lib/ui/widgets.dart`, screen layouts |
  | Dev E, guide | `docs/guide/` |
  | Dev F (Rand), AI model | `ml/` |

- In `lib/ui/strings.dart`, which everyone edits, keep your strings in one
  block per feature.

## Privacy and secrets

- Message text and sender numbers never leave the phone. The server may
  receive only a website name or a download request. Anything else that sends
  data off the phone needs the product owner's approval first.
- One exception, approved by the product owner on 30.12.2026 (#232): when the
  user asks the guardian about a hidden message, and says yes to the exact text
  on the screen, that one message's text is sent to the guardian by SMS, with
  its links made untappable. The sender's number is not sent, nothing goes to a
  server, and nothing is sent without the yes.
- Never commit a secret: no API keys, keystores, tokens or passwords. Keys
  live in GitHub Actions secrets or in the Worker's secrets.
- New packages or copied code must be MIT, BSD or Apache-2.0 and listed in
  `THIRD_PARTY.md`.
