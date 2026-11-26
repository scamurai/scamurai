# scamurai · SafeSMS

An SMS app that protects older people from fraud, phishing and scam messages. It becomes the phone's default SMS app and hides scam messages before they show up anywhere.

**Sprint 0 (25 Nov – 2 Dec 2026):** an Android proof of concept. Can a Flutter app hold the default SMS role and stop a scam SMS from appearing anywhere within 1 second?

## Run it

Requires **Flutter 3.44.0** (stable), the same version CI uses, plus an Android emulator or phone running Android 10 or later.

```sh
flutter pub get
flutter run
flutter test
```

## Layout

| Folder | Owner | What |
|---|---|---|
| `lib/filter/` | Filter team | `SmsFilter.decide()` and the rules |
| `lib/sms/` | App team (A1, A2) | Receiving, storing, sending SMS |
| `lib/ui/` | App team (A3, A4) | Theme and screens |
| `test/data/` | F2 | Shared SMS dataset |
| `android/` | A1 only | Native receivers |

There are two handshakes: `lib/filter/sms_filter.dart` between the teams, and `lib/sms/message_repository.dart` inside the App team. Each has a fake version, so nobody has to wait for anyone else.

## Git workflow (GitFlow)

| Branch | From | Merges into | Example |
|---|---|---|---|
| `master` | — | — | Released versions only, tagged `v0.1` and so on |
| `develop` | — | — | Integration; all daily work lands here |
| `feature/<issue>-<title>` | `develop` | `develop` | `feature/5-rules-engine` |
| `bugfix/<issue>-<bug-name>` | `develop` | `develop` | `bugfix/27-rtl-inbox-alignment` |
| `release/<version>` | `develop` | `master` (then back into `develop`) | `release/0.1` |
| `hotfix/<issue>-<bug-title>` | `master` | `master` and `develop` | `hotfix/31-crash-on-empty-sms` |

- Every task is a GitHub issue: description, proposed solution, "Done when", assignee, the `app` or `filter` label, and `sprint-0`. Move it across the board: To do → In progress → Done.
- Never push directly to `master` or `develop`. Use a pull request with `Closes #N`, green CI, and one approving review. Keep pull requests small.
- Commits follow Conventional Commits in English: `type: what I did (#issue)`, where type is feat, fix, test, docs, refactor or chore. Commit small and often.
- Before committing, run `dart format .` and `flutter analyze` and fix every issue. Never commit secrets.
- New packages or copied code: MIT, BSD or Apache-2.0 only, and add them to [THIRD_PARTY.md](THIRD_PARTY.md).
- Every main folder has a short README. Public APIs get `///` doc comments. Record decisions in the issue or pull request, not only in WhatsApp.
