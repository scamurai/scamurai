# Sprint 1 SMS filtering evaluation

Measured on 15 December 2026 with the rules and blocklist from
[`develop` at `bcaae03`](https://github.com/scamurai/scamurai/commit/bcaae030298d31a13ebc9adc1f790278f0281d65)
using Flutter 3.44.0 and Dart 3.12.0. The evaluator runs the offline filter.
Both `suspicious` and `malicious` count as blocked.

## Go/no-go evidence

| Dataset | Analysed | TP / TN / FP / FN | Accuracy | Precision | Recall |
|---|---:|---:|---:|---:|---:|
| Scamurai project corpus | 44 | 22 / 21 / 0 / 1 | 97.7% | 100.0% | 95.7% |
| UCI SMS Spam Collection | 5,171 | 0 / 4,518 / 0 / 653 | 87.4% | Undefined | 0.0% |
| NCSU SMS Phishing Data Releases | 37,475 | 24 / 0 / 0 / 37,451 | 0.1% | 100.0%¹ | 0.1% |

¹ NCSU contains only positively labelled messages. Its precision is an
arithmetic result with no negative examples and cannot estimate real-world
precision or the false-positive rate.

- **Project criteria passed.** The rules blocked 22 of 23 unsafe messages and
  passed all 21 legitimate messages. False positives were 0/21 (0.0%).
  False negatives were 1/23 (4.3%), with `scam-23` the only miss. Exact
  three-way verdicts matched 34/44. The team used this small corpus for tuning
  and redacted some URLs, so these results do not estimate unseen performance.
- **External recall was low.** The older UCI set measures general spam, with
  653 missed spam messages and no predicted positives. Its accuracy is the
  ham share of the corpus, and its false-positive rate was 0/4,518 (0.0%).
  NCSU supplied 37,475 unique, externally flagged phishing texts with no
  known-safe samples. The filter missed 37,451 (99.9%). These populations
  differ from the Hebrew and English Israeli messages the project targeted.
- **Device evidence.** The baseline Android CI emulator run on the tested
  commit delivered 21/21 safe SMS and decided 44/44 within one second
  (p95 252 ms). There were no leaks after a blocking verdict. One scam was
  classified safe and appeared. Earlier open/closed emulator runs and the
  phone-test gap are recorded in the merged [dataset and device PR](https://github.com/scamurai/scamurai/pull/40).
  [Baseline emulator CI](https://github.com/scamurai/scamurai/actions/runs/49395669757)

The project reaches its numeric detection target on its tuned corpus. The
external results show that those numbers cannot be generalized. The live
reputation path and on-phone timing are distinct tests. A physical-phone
dataset run, a previous-app UI check and the historical presentation handoff
remain unverified.

## Final review of external misses

I repeated the measurements on every published row and on the exact-deduplicated
sets, leaving the SMS text and labels as published. I also replayed the
pre-tuning rules and blocklist from [PR #19](https://github.com/scamurai/scamurai/pull/19)
with the same evaluator. The current rules and both source datasets are unchanged.

| Control | UCI spam | NCSU phishing |
|---|---:|---:|
| Detected in all published positive rows | 0/747 | 53/68,029 |
| Detected after exact deduplication | 0/653 | 24/37,475 |
| Missed and the app found no link, deduplicated | 536 | 41 |
| Missed even though the app found a link, deduplicated | 117 | 37,410 |
| Detected by the rules and blocklist from PR #19, deduplicated | 0/653 | 14/37,475 |

All 18 rules require a link and prescribed signal groups. Older UCI spam
often has no link, and its spam label describes a broader class than
Scamurai targets. NCSU directly covers phishing, and the link finder found
at least one link in 37,434 of its 37,475 evaluated texts. None matched the
bundled blocklist. That makes narrow phrase and domain coverage, rather than
parsing loss or record deduplication, the dominant NCSU limitation.

All 23 unsafe project texts contained Hebrew characters, compared with 29 of
the 37,475 NCSU texts. The pre-tuning rules and blocklist caught 1/23 of the
current project samples, compared with 22/23 now. The local corpus was used
for tuning, so its score has an in-sample advantage. The comparison cannot
separate tuning bias from locale, sender and campaign differences. A future
generalisability test needs a held-out, representative Israeli corpus with
both legitimate SMS and recent phishing. The review did not rewrite messages,
adjust labels, or alter the filter.

The [results slide](sprint1-sms-results.pptx) summarizes the original go/no-go
evidence and the external results for review now. The historical presentation
deadline and actual handoff remain unverified.

## Reproduce

Run from the repository root.

```sh
flutter pub get
dart tool/evaluate_filter.dart
benchmark_dir=$(mktemp -d)

curl -fsSL 'https://archive.ics.uci.edu/static/public/228/sms+spam+collection.zip' \
  -o "$benchmark_dir/uci.zip"
unzip -p "$benchmark_dir/uci.zip" SMSSpamCollection > "$benchmark_dir/SMSSpamCollection"
dart tool/evaluate_filter.dart --uci "$benchmark_dir/SMSSpamCollection"

curl -fsSL 'https://raw.githubusercontent.com/wspr-ncsu/sms-phishing/a4f18cedc9909cbf8234eea3c2028080a1e95cd4/phishing_messages.csv' \
  -o "$benchmark_dir/phishing_messages.csv"
python3 - "$benchmark_dir" <<'PY'
import csv
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
seen = set()
records = []
with (root / "phishing_messages.csv").open(newline="", encoding="utf-8") as source:
    for index, row in enumerate(csv.DictReader(source), 1):
        body = row["message"]
        if not body or not body.strip() or body in seen:
            continue
        seen.add(body)
        records.append({
            "id": f"ncsu-{index}", "sender": "", "body": body,
            "isContact": False, "expected": "malicious",
            "source": "MIT-licensed NCSU SMS Phishing Data Releases",
        })
(root / "ncsu.json").write_text(json.dumps(records), encoding="utf-8")
PY
dart tool/evaluate_filter.dart "$benchmark_dir/ncsu.json"
```

External evaluations use the source text without editing or visiting URLs,
and treat every sender as unsaved because the sources provide no contact status.
The evaluator reports counts and row IDs, and the raw messages stay out of Git.

- **UCI SMS Spam Collection**, Tiago Almeida and José María Gómez Hidalgo
  (2011), DOI `10.24432/C5CC84`. Source archive SHA-256
  `1587ea43e58e82b14ff1f5425c88e17f8496bfcdb67a583dbff9eefaf9963ce3`.
  The 5,574 published rows yielded 5,171 after removing 403 exact duplicate
  labelled records. Spam maps to blocked and ham to delivered. The dataset's
  published licence is CC BY 4.0. [Source and licence](https://archive.ics.uci.edu/dataset/228/sms+spam+collection)
- **NCSU SMS Phishing Data Releases**, Aleksandr Nahapetyan et al. (2024),
  from *On SMS Phishing Tactics and Infrastructure*. The MIT-licensed source
  CSV at the pinned commit above has SHA-256
  `d125c394af792faeb2b71b3f7100cad3b4cece02aff78cb4ec1fb9e7db90f230`.
  It contains 68,029 gateway messages marked as phishing by reputation feeds.
  The conversion removes 30,554 exact duplicate bodies, discards destination
  numbers and unrelated metadata, and preserves each first occurrence's
  position as its ID. [Dataset and licence](https://github.com/wspr-ncsu/sms-phishing/tree/a4f18cedc9909cbf8234eea3c2028080a1e95cd4), [study](https://robocall.science/publication/sp24/)
