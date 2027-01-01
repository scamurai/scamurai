# lib/sms

**Owner: App team (A1, A2).** Receiving, storing, reading and sending SMS.

| File | What |
|---|---|
| `message_repository.dart` | App-team handshake: `Message`, `MessageRepository` |
| `confirmed_send.dart` | Sends an SMS and waits until Android says whether it went out, for what the guardian gets |
| `fake_message_repository.dart` | In-memory version with Hebrew sample conversations, for building screens |
| `android_message_repository.dart` | Real version (A2): the phone's SMS store through the `safesms/sms` channel |
| `incoming_sms_handler.dart` | A1: contact lookup → `SmsFilter.decide()` → store + notify, or hide |
| `checked_messages.dart` | Which delivered messages passed every link check (`checked_messages.txt` in the app's folder, hashes only), for the "Checked" label |
| `hidden_store.dart` | Blocked messages (`blocked_sms.jsonl` in the app's folder; a blocked picture message also has a file in `hidden_mms`), all encrypted with a key in the Android Keystore (`HiddenStoreCipher.kt`). Messages the native fallback hid wait in `blocked_sms_fallback/`, one file each, until the store takes them in |
| `hidden_messages.dart` | `HiddenMessages`, what the spam folder reads, and which of its two groups a message is in. Only the background engine can decrypt the store, so it answers the screens through a port inside the app |
| `mms_receiver.dart` | Picture messages (MMS): download, then the same handler as an SMS. Every message on its way is a few files in the app's `mms` folder, so it is tried again after a failed download and not lost |
| `mms_pdu.dart` | Reads the binary MMS format (notification, message) and writes the answer to the operator |
| `release_hidden_sms.dart` | Moves a hidden message back to the phone's SMS store at its original time, and remembers it (`released_sms.txt`, hashes only) so the cleanup does not hide it again and the links of a released scam stay closed |
| `undecided_messages.dart` | At every start, checks the messages again that were hidden as `timeout` or `error`, without a decision: safe ones go to the inbox, the others get their real verdict |
| `blocked_senders.dart` | The senders the user blocked (`blocked_senders.json`, only on the phone), and the filter that hides their new messages |
| `website_report.dart` | Finds the website names in a message and sends them, and nothing else, to the server's `/report` |
| `existing_sms_cleanup.dart` | Setup cleanup: moves scams already in the phone's SMS store to the hidden store; safe to run again |
| `cleanup_record.dart` | Remembers that the cleanup checked every message, with which rules, and after which change of the default SMS app (`cleanup_done.txt`), so it does not run at every start |
| `background.dart` | Loads the bundled rule filter once and runs the handler in the headless engine |

The Kotlin side of the channel is `android/app/src/main/kotlin/com/technion/scamurai/sms/` (`SmsChannel` passes calls to `SmsStore`, which queries the Telephony provider).

- Reading needs `READ_SMS`; writing (sent messages, safe incoming messages) only works once SafeSMS is the **default SMS app**. Until then reads return an empty list.
- Picture messages are read and stored by `MmsStore.kt`. The app shows only those it received itself: older ones never went through the filter. A group message shows in the conversation with its sender.
- Contact names come from `READ_CONTACTS`; a non-null name is the "Known contact" label. `lib/ui/message_trust.dart` picks the label of every message.
- `flutter run --dart-define=FAKE_SMS=true` uses the fake data instead of the phone.
- **A1** receives SMS (also with the app closed), calls `SmsFilter.decide()`, and passes only `safe` messages to `saveIncoming()`.

Tests live in `test/sms/`.
