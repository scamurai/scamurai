# lib/setup

**Owner: App team (A4).** Becoming the default SMS app.

| File | What |
|---|---|
| `default_sms_role.dart` | `DefaultSmsRole` interface, the Android version (`safesms/setup` channel in `MainActivity.kt`) and a fake for tests |

The screen that uses it is `lib/ui/setup_screen.dart`; `lib/ui/home_gate.dart` decides between setup and inbox.
Tests live in `test/setup/`.
