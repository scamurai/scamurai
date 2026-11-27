# lib/filter

**Owner: Filter team. Sprint 0 scope: offline rules and a bundled domain list.**
The engine and link finder use pure Dart, with no platform or network calls.

| File | Purpose |
|---|---|
| `sms_filter.dart` | Shared `Sms`, `Verdict`, `SmsFilter` interface; changes need both leads |
| `rules_sms_filter.dart` | Rule engine; parse JSON once, call `decide()` for each SMS |
| `link_finder.dart` | Link hosts; exact/subdomain blocklist matching |
| `data/rules.json` | 12 initial Hebrew/English rules; tune using F2's real messages |
| `data/blocked_domains.json` | **Demo seed only:** reserved `il-post-delivery.example`, not a real threat feed |
| `fake_sms_filter.dart` | Original `SCAM` fake, retained for existing App-team tests |

## Decisions

1. A saved contact is always `safe`, even if it matches a rule or domain.
2. A listed host or its subdomain is `malicious`. Similar-looking suffixes do not match.
3. Every `allOf` group must have at least one matching phrase. Matching ignores
   case, repeated whitespace and invisible text-formatting characters. Each rule
   declares whether it also needs a link.
4. A `malicious` match overrides `suspicious`, regardless of rule order.
5. Otherwise return `safe`. A link, urgency or a brand name alone does not block.

The initial rules all require links plus phrase combinations. They are a baseline,
not a validated scam detector. They do not authenticate brands or detect every
scam, including scams without links. Phrase matching can also flag a legitimate
warning that quotes scam text; review false blocks with F2's dataset. Both
suspicious and malicious messages are hidden by the App team's handler.
Unicode domain names, obfuscated links and remotely updated rules are outside
this first implementation. No backend, online lookup or machine-learning model.

## Rule format

```json
{
  "id": "example-rule",
  "verdict": "suspicious",
  "requiresLink": true,
  "allOf": [["first phrase", "alternative phrase"], ["second signal"]]
}
```

Keep rules in the JSON array. Blocklist entries are bare ASCII domains, not URLs.
F3 must replace/extend the demo seed with reviewed malicious domains and record
their source/license before claiming real-world domain protection.

## Integration

`lib/sms/background.dart` loads both Flutter assets once, constructs
`RulesSmsFilter.fromJson(rulesJson, blocklistJson)`, then signals that the
background engine is ready. The synchronous `SmsFilter` interface is unchanged.

## Run from the repository root

```sh
flutter pub get
flutter test test/filter test/sms
dart tool/evaluate_filter.dart
```

F1's synthetic positive and safe cases live in `test/data/sprint0_rule_examples.json`.
F2's real-message collection belongs in `test/data/sms_dataset.json`; currently
that file still has only two made-up examples. The evaluator reports block rate,
false blocks and missed IDs, and warns when the set cannot verify Sprint 0 accuracy.
It does not print message bodies. An alternate dataset can be passed as an argument.

Before declaring the issue done, collect and review 20 real scam + 20 real safe
messages, catch at least 18 scams and pass all 20 safe messages. F3 still needs
emulator/real-phone evidence of no leaks and >=95% decisions within 1 second.
