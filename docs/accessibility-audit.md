# Accessibility audit (T-4.4.1, issue #84)

Screens checked: setup, inbox, conversation, new message.
The checks below run on every commit in `test/ui/accessibility_test.dart`.

## Result

| Done when | Result | How it is checked |
|---|---|---|
| Default text is at least 20 pt | Pass after one fix | Test measures the size every text is painted at, on every screen |
| Every action within 2 taps of the inbox | Pass | Table below, and one test per action |
| Accessibility Scanner reports zero errors | 1 real finding, fixed; the rest are scanner limits | See "Accessibility Scanner run" below |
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

Galaxy S22 (SM-S908E), Android 16, Accessibility Scanner 2.5.1, release
build of commit 14c7979, 13 Dec 2026. Setup was not scanned (the app was
already the default SMS app).

| Screen | Suggestions | What |
|---|---|---|
| Inbox | 5 | 5 x "Unexposed text" |
| Conversation | 9 | 1 x text contrast, 8 x "Unexposed text" |
| New message | 1 | 1 x touch target |

- **Text contrast (fixed):** the reply box outline was the default
  #757780, 4.46:1 on white (minimum 4.5:1). It is now #555555, 7.4:1.
- **Unexposed text (not a defect):** the scanner reads the screen with
  text recognition that cannot read Hebrew (it read "הודעות" as "NIyTI"),
  so it believes the text on screen differs from the screen-reader label.
  Rows with Latin names were not flagged. The labels are checked by the
  tests instead.
- **Touch target (not a defect):** a contact row cut off by the bottom of
  the list at that scroll position, 49 px visible. Full rows are about
  230 px.

### Re-scan after the fix

Same phone, release build of commit 3ce77dc.

| Screen | Suggestions | What |
|---|---|---|
| Conversation | 8 | 8 x "Unexposed text"; the contrast suggestion is gone |
| New message | 2 | 2 x "Unexposed text" when no row is cut off by the list edge |

The touch-target suggestion follows whichever contact row is cut off by
the edge of the list and disappears when none is, so the rows themselves
are large enough. What remains is only the Hebrew text-recognition limit.
