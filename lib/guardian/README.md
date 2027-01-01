# Guardian

The guardian is one person from the contacts who helps the user with suspicious messages. Everything works by SMS between the two phones: no server, no account and no app on the guardian's phone.

| File | What it does |
|---|---|
| `guardian.dart` | `GuardianStore` keeps the guardian in `guardian.json`, in the app's own folder. `GuardianController` names one and sends the first SMS, or removes them |

- There is at most one guardian. Nobody is named without a yes on the screen that says what they will receive.
- The first SMS says that they were named and how to stop it: they ask the user to remove them. They are named only once Android says that it went out (`lib/sms/confirmed_send.dart`). When it does not go out, nobody is named.
- The first SMS stays in the conversation with the guardian, so the user can see what was sent.
- The setting is behind the PIN, in `lib/ui/guardian_settings.dart`.
