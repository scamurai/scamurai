/// Who the sender of a message is to the user.
///
/// This says nothing about the text: a sender name can be faked, so a scam
/// link is blocked whatever the level (except for a saved contact, see
/// `RulesSmsFilter`).
enum SenderTrust {
  /// Saved in the phone's contacts.
  contact,

  /// On the list of trusted senders that comes with the app.
  trustedSender,

  /// Added by the user.
  personalWhitelist,

  /// None of the above.
  unknown;

  /// Whether the inbox shows this sender in strict mode.
  bool get isKnown => this != unknown;
}

/// Sorts senders into the levels of [SenderTrust].
///
/// Pure Dart with everything in memory, so it answers at once, also when the
/// app is closed.
class SenderClassifier {
  /// Creates a classifier from the bundled [trustedSenders] and the user's
  /// own [personalWhitelist]. Both hold phone numbers or sender names, in
  /// any spelling [senderKey] treats as the same. Blank entries are ignored.
  SenderClassifier({
    Iterable<String> trustedSenders = const [],
    Iterable<String> personalWhitelist = const [],
  }) : _trustedSenders = _keys(trustedSenders),
       _personalWhitelist = _keys(personalWhitelist);

  final Set<String> _trustedSenders;
  final Set<String> _personalWhitelist;

  /// The level of [sender], exactly as received. With several that fit, the
  /// first in the order of [SenderTrust] wins. [isContact] comes from the
  /// phone's contacts, like `Sms.isContact`.
  SenderTrust classify(String sender, {required bool isContact}) {
    if (isContact) return SenderTrust.contact;
    final key = senderKey(sender);
    if (key.isEmpty) return SenderTrust.unknown;
    if (_trustedSenders.contains(key)) return SenderTrust.trustedSender;
    if (_personalWhitelist.contains(key)) return SenderTrust.personalWhitelist;
    return SenderTrust.unknown;
  }

  static Set<String> _keys(Iterable<String> senders) => {
    for (final sender in senders)
      if (senderKey(sender).isNotEmpty) senderKey(sender),
  };
}

/// One spelling for each sender, for comparing them.
///
/// An Israeli number is the same with `+972`, `00972` or a leading `0`, and
/// with or without spaces, brackets and any kind of dash. A mobile number is
/// also the same without its leading `0`. A sender name is the same in capital
/// and small letters. Only whole senders are equal: `Leumi` is not
/// `Leumi-Info`.
String senderKey(String sender) {
  final text = sender.replaceAll(_invisibleCharacters, '').trim();
  if (!_phoneNumber.hasMatch(text)) {
    return text.toLowerCase().replaceAll(_whitespace, ' ');
  }
  final digits = text.replaceAll(_notDigit, '');
  final isInternational = text.contains('+') || digits.startsWith('00');
  final number = digits.replaceFirst(_leadingZeros, '');
  // Without a + this is only the country code when a whole number follows,
  // so a short local number that begins with 972 is left alone.
  if (number.startsWith('972') && (isInternational || number.length >= 11)) {
    return '0${number.substring(3).replaceFirst(_leadingZeros, '')}';
  }
  if (isInternational) return '+$number';
  // An Israeli mobile number that was written without its first 0.
  return digits.length == 9 && digits.startsWith('5') ? '0$digits' : digits;
}

final _invisibleCharacters = RegExp(
  r'[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]',
);
final _whitespace = RegExp(r'\s+');
// Brackets may open before the first digit or the +. The dashes are the normal
// one, the typographic ones (U+2010 to U+2015) and the minus sign (U+2212).
final _phoneNumber = RegExp(r'^\(?\+?\(?[0-9][0-9\s().\u2010-\u2015\u2212-]*$');
final _notDigit = RegExp(r'[^0-9]');
final _leadingZeros = RegExp(r'^0+');
