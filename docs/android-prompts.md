# SafeSMS setup on Android

Open **SafeSMS**, then choose **התחילו** (Hebrew) or **ابدأ** (Arabic). The labels in Android dialogs depend on the device language and manufacturer.

| Permission or role | How to grant it | What it enables |
|---|---|---|
| Default SMS app | Select **SafeSMS**, then **Set as default**. If Android does not present the chooser, open **Settings → Apps → Default apps → SMS app**. | Android grants SMS read, receive, and send permissions with the role. SafeSMS uses the role to receive new SMS, filter them, and access the SMS store. |
| Contacts | Allow the prompt if shown, or check **Settings → Apps → SafeSMS → Permissions**. | Search saved contacts, show their names and Known contact labels, and let saved contacts pass the filter. Without access, senders are treated as unknown. |
| Notifications | Allow the prompt if shown on Android 13 or later, or check SafeSMS notification settings. | Notifications for safe messages. Safe messages can still appear in the inbox when notifications are disabled. |

Android may grant Contacts and Notifications with the role. The Android 14 Google APIs emulator used for the MVP audit granted both without separate prompts. The role chooser was observed on a clean install. Record any additional device-specific prompts under [issue #6](https://github.com/scamurai/scamurai/issues/6).

For a fresh demonstration, use a disposable emulator or test device. After testing on a phone, restore the previous default SMS app in Android settings.
