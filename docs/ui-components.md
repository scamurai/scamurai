# Shared UI components

What a new screen can use today from [`lib/ui/widgets.dart`](../lib/ui/widgets.dart) and [`lib/ui/theme.dart`](../lib/ui/theme.dart) (T-13.1, #133).

The list describes the Floating design (#135, #136), which is in `develop`. A screen built only from these parts gets the look, the text sizes and the screen-reader labels without extra work.

## Components in `widgets.dart`

### The top of a screen

| Component | Use it for | Main parameters | Used today in |
|---|---|---|---|
| `LargeTitleHeader` | The large title of a screen, with an optional back button and a control across from it. Tells a screen reader which screen opened. | `title`, `showBack`, `trailing` | Inbox, new message |
| `SearchPill` | The button that opens a search: a magnifier and a word. | `label`, `onTap` | Inbox |
| `SearchField` | A large search field with a close button beside it. | `controller`, `hint`, `closeLabel`, `onChanged`, `onClose`, `autofocus` | Inbox and conversation search |
| `kSearchPanelColor` | The background behind a `SearchField`. | colour constant | Inbox and conversation search |

### Lists

| Component | Use it for | Main parameters | Used today in |
|---|---|---|---|
| `PersonRow` | A row about one person: picture, name, something across from it such as the time, and lines under it. Read as one button. | `avatar`, `title`, `trailing`, `lines`, `onTap` | Inbox, new message |
| `ContactAvatar` | The round picture: a letter on blue for a contact, a person on grey for anyone else, or an icon. | `contactName`, `size`, `icon` | Inbox, conversation, new message |
| `SenderName` | A contact name, or the number when there is no contact. Keeps phone numbers left-to-right. | `address`, `contactName`, `style` | Inbox, search results, conversation |
| `TitleWithTime` | A name with a time or date across from it, or under it where there is no room. `PersonRow` uses it for its `trailing`. | `title`, `time` | Inbox, search results, spam folder |
| `TrustLabel` | How far a message can be trusted: "Known contact" and "Trusted sender" in blue, "Checked" and "Unknown sender" in dark grey, each with its own icon. | `TrustLevel.knownContact`, `.trustedSender`, `.checked` or `.unknownSender` | Inbox, conversation. `trustLevelOf` in `message_trust.dart` picks the level of a message |
| `SectionHeading` | A bold heading over a group of rows. | the text | Inbox search results |
| `NavigationRow` | A row that opens another screen: a blue icon, a title, lines under it, and an arrow. `compact` makes it lower. | `icon`, `title`, `onTap`, `lines`, `compact` | Settings, spam folder, inbox (the spam folder row) |
| `TappableRow` | Any other row that opens something. A screen reader hears the whole row as one button. | `onTap`, `child` | Inbox search results |

### Buttons

| Component | Use it for | Main parameters | Used today in |
|---|---|---|---|
| `FloatingPillButton` | The main action of a list, floating over it. | `icon`, `label`, `onPressed` | Inbox ("new message") |
| `HeroButton` | The one big button of a first-run screen. | `label`, `onPressed` | Setup |
| `SoftButton` | A full-width light blue button, beside a `FilledButton` that matters more. | `icon`, `label`, `onPressed` | Guardian screens |
| `GlassIconButton` | A round floating button: `GlassIconButton.icon(...)`, or `GlassIconButton.back()` for the back button. | `icon`, `label`, `onPressed` | Conversation |

### Telling the user something

| Component | Use it for | Main parameters | Used today in |
|---|---|---|---|
| `MessageBanner` | An error, or a short note, that must be noticed. A screen reader announces it. | `message`, `tone`: `BannerTone.error` or `BannerTone.info` | Setup |
| `InfoPoint` | One thing that will happen: an icon, a bold title and a sentence. | `icon`, `title`, `text` | Guardian screens |
| `QuotedText` | The text of a message, whole and plain, before it is sent. Links in it cannot be tapped. | the text | Guardian screens |
| `EmptyState` | A list with nothing in it: an icon and a sentence saying why. | `icon`, `message` | Inbox, new message |
| `LoadingIndicator` | The spinning circle while something loads, announced to screen readers. | none | Inbox, conversation |

### A conversation

| Component | Use it for | Main parameters | Used today in |
|---|---|---|---|
| `MessageBubble` | One message, sent or received, with its time. | `message`, `onRetry`, `hasTail`, `highlight`, `isCurrentResult`, `links`, `onOpenLink` | Conversation |
| `WebsiteName` | The name of a website, large and whole. | the host | The question before a link opens, and the mini browser |
| `DayHeading` | The line with the day, above the first message of each day. The bubbles under it have `showDay: false`. | the time | Conversation |
| `ReplyBox` | The text field with "Send", which shows once something is typed. | `onSend` | Conversation |
| `HeaderFade` | The white that messages scroll away under, behind a floating header. | `child` | Conversation |
| `GlassPanel` | A rounded white panel floating on a soft shadow. | `radius`, `child` | Conversation |

A row for a message in a new list, such as the spam folder:

```dart
PersonRow(
  avatar: ContactAvatar(contactName: message.contactName),
  title: SenderName(
    address: message.address,
    contactName: message.contactName,
  ),
  lines: [
    TrustLabel(trustLevelOf(context, message)),
    Text(message.body, maxLines: 2, overflow: TextOverflow.ellipsis),
  ],
  onTap: () => _open(message),
)
```

## The guardian screens

[`lib/ui/guardian_screens.dart`](../lib/ui/guardian_screens.dart) (T-9.7, #229) has the finished layout. It saves and sends nothing: each screen gets what to show and says what was tapped. To click through them with made-up contacts, run `flutter run -t tool/design/guardian.dart`, with `--dart-define=LANG=ar` for Arabic.

| Screen | Use it for | Main parameters | Needed by |
|---|---|---|---|
| `GuardianScreen` | The settings screen: picks a contact, or shows who was picked with a button to stop, which asks first. | `guardian`, `contacts`, `onPicked`, `onRemove`, `error` | #230 |
| `GuardianConfirmScreen` | The question before a guardian is set, with what they will receive. | `guardian`, `onYes`, `error` | #230 |
| `AskGuardianButton` | The button on a hidden message, above "move back". Show it only when there is a guardian. | `guardian`, `onPressed` | #232 |
| `AskGuardianScreen` | The question before a message is sent. Give it exactly the text that will be sent, with its links already made untappable. | `guardian`, `text`, `onYes`, `error` | #232 |

Pass `onYes: null` while it is being saved or sent, so that it cannot be tapped twice. The texts are in the guardian block of `strings.dart`; `askGuardianDone` is for after sending.

## Already styled by the theme

Use the plain Flutter widget and do not set a colour, font or size on it.

- **Buttons:** `FilledButton`, `FloatingActionButton.extended`
- **Fields:** `TextField`
- **Structure:** `AppBar`, `Divider`
- **Text:** `Theme.of(context).textTheme`: `titleMedium` for a row's title, `bodyMedium` for reading text, `bodySmall` for the smallest text allowed (20)

Constants:

- **Text sizes:** `kMinTextSize` (20), `kBodyTextSize` (22)
- **Text colours:** `kTextColor`, `kQuietTextColor` for times and previews
- **Meaning:** `kPrimaryColor` (blue, for what can be tapped), `kTrustedColor` (the same blue), `kErrorColor` (always with an icon or words)

## Not shared yet

These exist only inside one screen, or not at all. Do not copy them into a new screen.

| Missing | Where it is now | Likely needed by |
|---|---|---|
| Large button for choosing one of two options | Not needed as a component: #122 uses a tall `FilledButton`, which the theme styles. `HeroButton` is for a single action and cannot mark the current choice | Mode choice (#122) |

Need one of these, or something else? Comment on #137 with the screen it is for. Only Dev D changes `theme.dart` and `widgets.dart`.
