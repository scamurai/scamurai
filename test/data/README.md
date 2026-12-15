# test/data

Shared SMS dataset used by F1 (rule tests), F2 (accuracy script) and F3 (mock sender, leak test).
Owner: F2.

## `sms_dataset.json`

A JSON array. Each entry:

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Unique, e.g. `scam-07`, `safe-12` |
| `sender` | string | Number or sender ID as it appeared (anonymised) |
| `body` | string | Full text, kept as received apart from anonymising |
| `isContact` | bool | Would the sender be a saved contact for the recipient |
| `expected` | `safe` \| `suspicious` \| `malicious` | The correct verdict |
| `source` | string | Where it came from, e.g. `PO family, Nov 2026` |

Target for Sprint 0: 20 real scam + 20 real safe messages, Hebrew and English (HLD T-2.5).

Current scam entries (`scam-*`) are real Israeli scam SMS quoted in public warnings
(police, banks, news and security sites); each `source` names the page. Where the
warning quoted only part of the message, the fragments are joined and the source
says so. Where the warning did not publish the link, the body uses the placeholder
`https://link-not-published.invalid` (a reserved, never-resolving domain), because
every one of these scams arrived with a link. Never add the placeholder to the blocklist.

## Anonymising (required before committing)

- Replace private phone numbers with `+97250000000N`.
- Replace names, ID numbers, addresses and account numbers with fake ones.
- Keep scam links, sender IDs and brand names as they are, since the filter needs them.

`test/data/sms_dataset_test.dart` fails CI if an entry breaks this format.

## Evaluation

Run `dart tool/evaluate_filter.dart` from the repository root. It reports
accuracy, precision, recall, all four confusion counts, false-positive and
false-negative rates, and up to 25 IDs in each error category. The project corpus
contains 23 unsafe and 21 safe anonymised messages. It includes public warning
excerpts and private contributions, and it was used to tune the rules.
The [Sprint 1 evaluation report](../../docs/sprint1-sms-accuracy.md) records
that result and two independently sourced, licensed offline benchmarks. The
external source files are downloaded for evaluation and left out of the repo.

`sprint0_rule_examples.json` contains separate **synthetic** positive/safe cases
for each rule's unit test. Do not count these as F2's real-message collection.

## Device test (F3)

`tool/device_test.dart` sends this dataset to an emulator and checks for leaks.
Use a debug build (`flutter run`) set as the default SMS app, then:

```sh
dart tool/device_test.dart send                # app open
dart tool/device_test.dart check               # writes build/device_test_report.md
dart tool/device_test.dart send --app-closed   # app closed (process killed)
dart tool/device_test.dart check
```

`check` reads the phone's SMS store, SafeSMS's hidden store, the shown
notifications and the `SMS decided … ms` log lines, then prints pass/fail for
each go/no-go criterion. Leaks (blocked but still visible) are reported
separately from filter misses. On a real phone, run `send --manual` (records the
start time and prints the messages), text each message from a second phone,
then run `check`.
