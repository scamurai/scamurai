# lib/setup

**Owner: App team (A4).** Becoming the default SMS app.

| File | What |
|---|---|
| `default_sms_role.dart` | `DefaultSmsRole` interface, the Android version (`safesms/setup` channel in `MainActivity.kt`) and a fake for tests |

The screen that uses it is `lib/ui/setup_screen.dart`; `lib/ui/home_gate.dart` decides between setup and inbox.

When SafeSMS becomes the default SMS app, `home_gate.dart` asks for contacts and notifications and then calls `cleanExisting()`: the background engine runs the filter over the messages already on the phone and moves scams to the hidden store (`lib/sms/existing_sms_cleanup.dart`). It also runs on every launch, which covers a role given in the phone's settings; a second run changes nothing.
Tests live in `test/setup/`.
