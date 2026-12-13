# Accessibility audit (T-4.4.1, issue #84)

Screens checked: setup, inbox, conversation, new message.
The checks below run on every commit in `test/ui/accessibility_test.dart`.

## Result

| Done when | Result | How it is checked |
|---|---|---|
| Default text is at least 20 pt | Pass after one fix | Test measures the size every text is painted at, on every screen |
| Every action within 2 taps of the inbox | Pass | Table below, and one test per action |
| Accessibility Scanner reports zero errors | **To do on a phone** | Run the scanner on each screen and attach the screenshots to #84 |
| Every control has a screen-reader label | Pass after fixes | Flutter's `labeledTapTargetGuideline` on every screen, plus tests of what is read |

The same tests also run Flutter's tap-target (48 x 48) and text-contrast
checks, the other two things Accessibility Scanner looks at. Both pass on
every screen.

## What was found and fixed

| Screen | Problem | Fix |
|---|---|---|
| New message | The "To: name or number" label shrank to 16.5 when it floated above the field | Floating labels are now drawn at 20 (`theme.dart`) |
| Inbox | A row was not announced as a button, and the avatar letter was read as a stray letter | The row is one button: name, "Known contact", time, preview (`TappableRow`) |
| New message | Same for contact rows and the "write to number" row | Same |
| Conversation | Text and time were two separate stops, and nothing said who wrote a message | One stop per message; sent messages start with "me:" |
| Inbox, conversation | The loading circle had no label | Announced as "loading" |

## Taps from the inbox

| Action | Taps |
|---|---|
| Read a conversation | 1 (the row) |
| Reach the reply box and Send button | 1 (the row) |
| Start a new message | 1 (New message) |
| Choose who gets a new message, reach the reply box | 2 (New message, the contact) |
| Send a failed message again | 2 (the row, Send again) |
| Back to the inbox | 1 from any screen |

Typing is not counted as taps.

## Accessibility Scanner run

Not done yet. Record here: phone, Android version, app build, and the
number of suggestions per screen (setup, inbox, conversation, new message).
