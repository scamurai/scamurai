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

Target for Sprint 0: 20 real scam + 20 real safe messages, Hebrew and English (HLD T-2.5). The two `example-*` entries are made up and can be removed once real data is in.

## Anonymising (required before committing)

- Replace private phone numbers with `+97250000000N`.
- Replace names, ID numbers, addresses and account numbers with fake ones.
- Keep scam links, sender IDs and brand names as they are, since the filter needs them.

`test/data/sms_dataset_test.dart` fails CI if an entry breaks this format.

## Evaluation

Run `dart tool/evaluate_filter.dart` from the repository root. It reports the
current filter's block rate, false blocks and missed IDs. The initial two examples
cannot verify real-world accuracy; Sprint 0 needs 20 real scam + 20 real safe SMS.

`sprint0_rule_examples.json` contains separate **synthetic** positive/safe cases
for each rule's unit test. Do not count these as F2's real-message collection.
