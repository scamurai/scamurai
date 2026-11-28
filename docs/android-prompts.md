# Setup prompts on Android 13–16 (A4)

What the senior sees after pressing **התחילו** on the setup screen, in order.
The SMS permissions (read, send, receive) come with the default-SMS role, so they are **not** asked separately.

Fill in the "Seen on" columns on the emulator (and the real phone, Android 16, on Tue 1 Dec), and attach a screenshot of each prompt to issue #6.

| # | Prompt | When | Android 13 (API 33) | Android 14 (API 34) | Android 15 (API 35) | Android 16 (API 36) | Real phone |
|---|---|---|---|---|---|---|---|
| 1 | **Default SMS app** – a list of SMS apps; the user picks SafeSMS and confirms ("Set as default") | Always on first run | ☐ | ☐ | ☐ | ☐ | ☐ |
| 2 | **Contacts** – "Allow SafeSMS to access your contacts?" (Allow / Don't allow) | After 1 is accepted | ☐ | ☐ | ☐ | ☐ | ☐ |
| 3 | **Notifications** – "Allow SafeSMS to send you notifications?" (Allow / Don't allow) | After 1 is accepted; Android 13+ only | ☐ | ☐ | ☐ | ☐ | ☐ |

Record the exact wording you see (in Hebrew, with the phone set to Hebrew) – it differs between manufacturers.

## If the senior says no

- **No to 1:** the setup screen stays, shows a red sentence asking to press again, and a "פתיחת הגדרות הטלפון" link. After two refusals Android stops showing the dialog; the link opens *Settings → Apps → Default apps → SMS app*.
- **No to 2:** the app works, but contacts show as phone numbers and get no "איש קשר מוכר" label.
- **No to 3:** the app works, but safe messages arrive without a notification.

## How to reset for the next senior

```sh
adb shell pm clear com.safesms.app          # forget permissions and data
# then set the old SMS app back as default in Settings → Default apps
```
