# lib/ui

**Owner: App team (A3, A4).** Theme and screens.

- Hebrew, right-to-left, text 20pt or larger, high contrast.
- Read data only through `MessageRepository` (`lib/sms/`). Use `FakeMessageRepository` until the real one is ready.
- Hebrew or Arabic, following the phone's language (`pickLocale` in `app.dart`); anything else falls back to Hebrew. Both are right-to-left.
- All text lives in `strings.dart` (`Strings.he`, `Strings.ar`); widgets use `Strings.of(context)`. Add a text to both languages.

| File | Package | What |
|---|---|---|
| `theme.dart` | A3 | Colours, text sizes (minimum 20), button sizes |
| `app.dart` | A3 | `SafeSmsApp`: Hebrew locale, RTL, theme |
| `inbox_screen.dart` | A3 | Conversations, newest first, live updates, a trust label on every row |
| `conversation_screen.dart` | A3 | Message bubbles, the day above each day's first one, the sender's one trust label at the top, and the reply box |
| `message_picture.dart` | B | The pictures of an MMS above its bubble, and the words that stand for a picture |
| `message_trust.dart` | A | Picks the one trust label of a delivered message: known contact, trusted sender, checked or unknown sender |
| `scam_link_warning.dart` | B | The trust label of a message, or a warning in its place when a saved contact sent a link to a known scam website |
| `message_links.dart` | A3 | Which links of a message can be opened and where: in the phone's browser from contacts and trusted senders, in the mini browser from unknown senders, never in a scam. And the question before one opens |
| `mini_browser_screen.dart` | D | A website from the link of an unknown sender, inside the app: its name, a close button and the page, where the user types only on a trusted website. Each website is checked before it loads, and a scam website is stopped with a warning. The page and its guards are in `android/.../browser/MiniBrowser.kt` |
| `notification_taps.dart` | A1 | Opens the conversation of a tapped notification; clears its notification when the chat is seen |
| `spam_folder_screen.dart` | B | Spam folder: Unknown senders, and Blocked as scam behind the PIN; releasing a message and trusting its sender |
| `report_button.dart` | B | Report button of a received message: sends the website name, or blocks the sender when there is none; and the bar that unblocks |
| `guardian_screens.dart` | D | Layout of the guardian screens: picking one person, what they will receive, and asking them about a hidden message |
| `ask_guardian.dart` | A | The "ask my guardian" button under a hidden message: shows the SMS, asks, and sends it |
| `guardian_settings.dart` | A | The guardian setting: picks one contact, asks, names them and sends the first SMS, and removes them. `lib/guardian/` keeps the guardian |
| `widgets.dart`, `format.dart`, `strings.dart` | A3 | Shared pieces |
| `setup_screen.dart`, `home_gate.dart` | A4 | First-run screen with one big button; setup until SafeSMS is the default SMS app |

Building a new screen? Start from the list of shared components in [`docs/ui-components.md`](../../docs/ui-components.md).

Tests live in `test/ui/` and `test/setup/`. `test/ui/accessibility_test.dart` is the accessibility audit (text size, labels, tap targets, contrast, taps from the inbox); results are in `docs/accessibility-audit.md`.
