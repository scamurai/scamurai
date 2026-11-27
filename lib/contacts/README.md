# lib/contacts

**Owner: App team.** Searching saved contacts on the new-message screen.

| File | What |
|---|---|
| `contacts_repository.dart` | `Contact`, `ContactsRepository`; the Android version (`safesms/contacts` channel, `ContactsChannel.kt`) and a fake with the same people as `FakeMessageRepository` |

Searching matches names and numbers. Without the contacts permission (asked on the setup screen) every search is empty, and the user can still type a number.
Tests live in `test/contacts/`.
