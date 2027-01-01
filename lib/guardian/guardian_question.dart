/// The SMS that asks the guardian about a hidden message: its text and nothing
/// else, with every link in it made untappable, like `post[.]example/pay`. The
/// guardian can still read where a link goes (#232).
///
/// Messaging apps turn many things into links, also without `https://`. So this
/// does not look for links: it breaks every dot and every `://` that a link
/// could be made of. Only a price or a date keeps its dots.
String guardianQuestion(String body) => body
    .trim()
    .replaceAll(_web, '')
    .replaceAll('://', '[:]//')
    .replaceAllMapped(
      _numberOrDot,
      (match) => match[0]!.length > 1 ? match[0]! : '[.]',
    );

final _web = RegExp('https?://', caseSensitive: false);

/// A price or a date on its own, or else a dot inside a word. Browsers also
/// take the dots of other scripts. Four numbers can be an address.
final _numberOrDot = RegExp(
  r'(?<![^\s₪$€(])[0-9]+(?:\.[0-9]+){1,2}(?=[\s.,!?)₪$€]|$)(?!\.\S)|'
  r'(?<!\.)\.(?=[\p{L}\p{M}\p{N}\p{Cf}%_-])|'
  r'[\u2024\u3002\uFE52\uFF0E\uFF61]',
  unicode: true,
);
