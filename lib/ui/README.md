# lib/ui

**Owner: App team (A3, A4).** Theme and screens.

- Hebrew, right-to-left, text 20pt or larger, high contrast.
- Read data only through `MessageRepository` (`lib/sms/`). Use `FakeMessageRepository` until the real one is ready.
- All Hebrew text lives in `strings.dart`, so wording can change after the senior test.

| File | Package | What |
|---|---|---|
| `theme.dart` | A3 | Colours, text sizes (minimum 20), button sizes |
| `app.dart` | A3 | `SafeSmsApp`: Hebrew locale, RTL, theme |
| `inbox_screen.dart` | A3 | Conversations, newest first, live updates, "Known contact" label |
| `conversation_screen.dart` | A3 | Message bubbles and the reply box |
| `widgets.dart`, `format.dart`, `strings.dart` | A3 | Shared pieces |
| `setup_screen.dart`, `home_gate.dart` | A4 | First-run screen with one big button; setup until SafeSMS is the default SMS app |

Tests live in `test/ui/` and `test/setup/`.
