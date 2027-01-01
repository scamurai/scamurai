# Guardian

The guardian is one person from the contacts who helps the user with suspicious messages. Everything works by SMS between the two phones: no server, no account and no app on the guardian's phone.

| File | What it does |
|---|---|
| `guardian.dart` | `GuardianStore` keeps the guardian in `guardian.json`, in the app's own folder. `GuardianController` names one and sends the first SMS, asks them about a hidden message, or removes them |
| `guardian_alerts.dart` | Tells the guardian that a confirmed scam was blocked. `guardian_alerts.json` remembers the last alert |
| `guardian_question.dart` | The SMS that asks about a hidden message: its text, with every link made untappable |

- There is at most one guardian. Nobody is named without a yes on the screen that says what they will receive.
- The first SMS says that they were named and how to stop it: they ask the user to remove them. They are named only once Android says that it went out (`lib/sms/confirmed_send.dart`). When it does not go out, nobody is named.
- The first SMS stays in the conversation with the guardian, so the user can see what was sent.
- An alert says when and what kind of scam, and nothing of the message. Only a message the rules, the blocklist or the server call malicious leads to one; not a suspicious one, a stranger hidden in strict mode, or a sender the user blocked.
- At most one alert an hour. What is blocked meanwhile is counted in the next alert, which goes out with the next scam. There is no timer. An alert that did not go out is not an alert: its scams are counted in the next one, which does not wait for the hour.
- The setup cleanup of old messages sends no alerts.
- A question holds the text of that one message and nothing else: not its sender, and no explanation. The screen shows the SMS letter for letter before the yes. "Sent" is shown only once Android says that it went out. The guardian only advises; the user releases the message.
- The setting is behind the PIN, in `lib/ui/guardian_settings.dart`.
