# lib/setup

**Owner: App team (A4).** Becoming the default SMS app.

| File | What |
|---|---|
| `default_sms_role.dart` | `DefaultSmsRole` interface, the Android version (`safesms/setup` channel in `MainActivity.kt`) and a fake for tests |

The screen that uses it is `lib/ui/setup_screen.dart`; `lib/ui/home_gate.dart` decides between setup and inbox.

When SafeSMS becomes the default SMS app, `home_gate.dart` asks for contacts and notifications and then calls `cleanExisting()`: the background engine runs the filter over the messages already on the phone and moves scams to the hidden store (`lib/sms/existing_sms_cleanup.dart`). Every launch asks for it too, which covers a role given in the phone's settings, but it checks the messages only once: again when the scam rules changed, when SafeSMS became the default SMS app again, or when the last check did not finish (`lib/sms/cleanup_record.dart`).
Tests live in `test/setup/`.
