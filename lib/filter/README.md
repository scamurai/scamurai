# lib/filter

**Owner: Filter team.** Pure Dart, no Flutter or platform imports, so it runs fast in the background handler.

| File | What |
|---|---|
| `sms_filter.dart` | The handshake: `Sms`, `Verdict`, `SmsFilter`. Changes need both team leads |
| `fake_sms_filter.dart` | "SCAM" in the body means malicious. The App team uses it until Mon 30 Nov |

The real rules engine (F1) goes here as another `SmsFilter`. Tests live in `test/filter/`.
Run them with `flutter test test/filter`.
