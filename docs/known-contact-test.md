# End-to-end test of the "Known contact" label (T-2.2.1, issue #87)

**Result: pass**, 14 Dec 2026.

A message that the filter would block is delivered when its sender is a
saved contact, and it shows exactly one label, "Known contact"
(איש קשר מוכר). The contact lookup is the phone's real contacts.

## Setup

| | |
|---|---|
| App | SafeSMS debug APK (`com.safesms.app`) built from `develop` at `bbc9e81`, default SMS app, contacts permission granted |
| Emulator | Android Emulator 36.5.10, AVD `Pixel_3a_2`, Android 15 (API 35) |
| Scam text | `Your parcel is held at customs pay 6 NIS to release http://isrilpost.co` (`isrilpost.co` is on the blocklist) |
| How messages were sent | `adb emu sms send <number> <text>` |

## Result

| Step | Sender | Expected | Result |
|---|---|---|---|
| Control | +972500000201, not a contact | Hidden | **Pass.** Verdict `malicious`; not in the SMS store, not in the inbox |
| The test | +972500000202, saved as "Michal Test" before the message | Delivered, one label | **Pass.** Verdict `safe`; stored (`type=1`); the inbox row shows the label once; the conversation shows the message and the label once, under the name |
| Contact saved later | +972500000203, saved as "Late Contact" while the app was running | Delivered, one label | **Pass on this build.** A harmless text sent before saving arrived with no label; the scam text sent after saving arrived with the label once, without restarting the app. See the note below for builds after #96 |

Label count per screen (from UI dumps):

| Screen | "Known contact" shown |
|---|---|
| Inbox after the control | 0 |
| Inbox after the test | 1 (the "Michal Test" row only) |
| Conversation with "Michal Test" | 1 (top bar) |
| Inbox at the end | 2 (one per contact row; the unknown senders have none) |

Log lines from the app:

```
SMS decided: verdict=malicious in 903ms   (+972500000201, control)
SMS decided: verdict=safe in 188ms        (+972500000202, Michal Test)
SMS decided: verdict=safe in 101ms        (+972500000203, harmless, not yet a contact)
SMS decided: verdict=safe in 76ms         (+972500000203, Late Contact)
```

## Contact saved while the app is running, after #96

The run above used `bbc9e81`, from before #96. Since #96 the app remembers
the contact list for 2 minutes, so on `develop` at `a9aaa20` the third row
fails: the scam text sent 4 to 6 seconds after saving the contact was
hidden (verdict `malicious`), and delivered with the label only when sent
again after the 2 minutes. This is issue #103.

With the fix for #103 (`bugfix/103-contacts-refresh-on-change`, `1239119`),
same emulator:

| Step | Result |
|---|---|
| Scam text from an unknown number | Hidden |
| Contact saved, scam text sent 4 s later | Delivered, label once in the inbox row and once in the conversation |
| Harmless text, then contact saved, scam text 4 s later | Delivered with the label, no restart |
| Contact deleted, scam text sent 5 s later | Hidden |

## How to repeat it

1. Install SafeSMS on an emulator and make it the default SMS app.
2. Send the scam text from an unknown number:
   `adb emu sms send +972500000201 Your parcel is held at customs pay 6 NIS to release http://isrilpost.co`.
   It must not appear.
3. Save a contact with another number, then send the same text from that
   number. It must appear in the inbox with one "Known contact" label.

The emulator console drops commas from the text; the link is unchanged.
