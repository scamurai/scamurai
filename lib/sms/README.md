# lib/sms

**Owner: App team (A1, A2).** Receiving, storing, reading and sending SMS.

| File | What |
|---|---|
| `message_repository.dart` | App-team handshake: `Message`, `MessageRepository` |
| `fake_message_repository.dart` | In-memory version with Hebrew sample conversations, for building screens |

- **A2** writes the real `MessageRepository` on the phone's SMS store.
- **A1** receives SMS (also with the app closed), calls `SmsFilter.decide()`, and passes messages that aren't malicious to `saveIncoming()`.

Tests live in `test/sms/`.
