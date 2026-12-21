# Shared UI components

What a new screen can use today from [`lib/ui/widgets.dart`](../lib/ui/widgets.dart) and [`lib/ui/theme.dart`](../lib/ui/theme.dart) (T-13.1, #133).

The new look arrives with #135. A screen built only from the parts below picks up most of it without being rewritten.

## Components in `widgets.dart`

| Component | Use it for | Main parameters | Used today in |
|---|---|---|---|
| `TappableRow` | A list row that opens something. A screen reader hears the whole row as one button. | `onTap`, `child` | Inbox, search results, compose |
| `SenderName` | A contact name, or the number when there is no contact. Keeps phone numbers left-to-right. | `address`, `contactName`, `style` (optional) | Inbox, search results, conversation title |
| `KnownContactLabel` | The green "Known contact" label with its icon. | `onDark: true` on the app bar | Inbox, conversation title |
| `SearchField` | A large search field with a close button beside it. | `controller`, `hint`, `closeLabel`, `onChanged`, `onClose`, `autofocus` | Inbox and conversation search |
| `LoadingIndicator` | The spinning circle while something loads, announced to screen readers. | none | Inbox, conversation |
| `kSearchPanelColor` | The background behind a `SearchField`. | colour constant | Inbox and conversation search |

```dart
TappableRow(
  onTap: () => _open(message),
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: SenderName(
      address: message.address,
      contactName: message.contactName,
    ),
  ),
)
```

## Already styled by the theme

Use the plain Flutter widget and do not set a colour, font or size on it.

- **Buttons:** `FilledButton`, `FloatingActionButton.extended`
- **Fields:** `TextField`
- **Structure:** `AppBar`, `Divider`
- **Text:** `Theme.of(context).textTheme`: `titleMedium` for a row's title, `bodyMedium` for reading text, `bodySmall` for the smallest text allowed (20)

Constants: `kMinTextSize` (20), `kBodyTextSize` (22), `kTextColor`, `kPrimaryColor`, `kTrustedColor`, `kIncomingBubbleColor`.

## Not shared yet

These exist only inside one screen, or not at all. Do not copy them into a new screen.

| Missing | Where it is now | Likely needed by |
|---|---|---|
| Section heading over a group of rows | Private in `inbox_screen.dart` | Spam folder (#64) |
| Contact avatar | Private in `inbox_screen.dart`; built again in `compose_screen.dart` | Spam folder (#64) |
| Message row (avatar, name, time, preview) | Private in `inbox_screen.dart` | Spam folder (#64) |
| Trust labels other than "Known contact" | Does not exist | Trust label (#63) |
| Large choice button | Does not exist | Mode choice (#122) |
| Warning or error banner | Does not exist; the red is written directly in two screens | Brand and link mismatch (#125) |
| Empty state | Plain centred text in each screen | Spam folder (#64) |

Need one of these, or something else? Comment on #135 with the screen it is for. Only Dev D changes `theme.dart` and `widgets.dart`.
