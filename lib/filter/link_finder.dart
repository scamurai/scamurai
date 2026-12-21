/// Extracts unique HTTP(S), `www`, and bare ASCII link hosts, in text order.
///
/// This is an offline finder, not a reputation check. Email addresses and
/// domain-looking text inside a URL's path, query, or user information do not
/// become extra hosts. Internationalised hosts must use their ASCII form.
List<String> findLinkHosts(String text) =>
    {for (final link in findLinks(text)) _normaliseHost(link.host)}.toList();

/// Extracts unique URLs in text order, preserving each path and query.
/// Scheme-less links are interpreted as HTTPS. Fragments stay local.
List<Uri> findLinks(String text) {
  final urls = _httpLinks.allMatches(text).toList();
  final emails = _emails.allMatches(text).toList();
  final candidates = <({int start, String value, bool hasScheme})>[
    for (final match in urls)
      (start: match.start, value: match[0]!, hasScheme: true),
  ];
  for (final match in _bareLinks.allMatches(text)) {
    if (urls.any((url) => _overlaps(match, url)) ||
        emails.any((email) => _overlaps(match, email))) {
      continue;
    }
    // Do not accept a suffix of a malformed host or an unsupported scheme.
    if (match.start > 0 && _hostContinuation.hasMatch(text[match.start - 1])) {
      continue;
    }
    if (match.end < text.length &&
        _hostContinuation.hasMatch(text[match.end])) {
      continue;
    }
    candidates.add((start: match.start, value: match[0]!, hasScheme: false));
  }
  candidates.sort((a, b) => a.start.compareTo(b.start));
  final links = <Uri>{};
  for (final candidate in candidates) {
    final value = candidate.value.replaceFirst(_trailingPunctuation, '');
    final uri = Uri.tryParse(candidate.hasScheme ? value : 'https://$value');
    if (uri == null || uri.host.isEmpty) continue;
    final host = _normaliseHost(uri.host);
    if (_domain.hasMatch(host) || _ipv4.hasMatch(host)) {
      links.add(uri.replace(host: host).removeFragment());
    }
  }
  return links.toList();
}

/// Whether [text] has something that looks like a link but that [findLinks]
/// cannot read, such as `https://пример.рф`. Nobody can say where it goes, so
/// such a text must never count as having only trusted links.
bool hasUnreadableLink(String text) {
  if (_linkStarts.allMatches(text).any((m) => findLinks(m[0]!).isEmpty)) {
    return true;
  }
  final readable = findLinkHosts(text);
  return _dottedWords.allMatches(text).any((match) {
    final word = match[0]!;
    final address = word.replaceFirst(_attachedPrefix, '');
    if (_notAscii.hasMatch(address)) return true;
    // [findLinks] does not see an address after "ב-".
    return address != word &&
        !findLinkHosts(address).every(readable.contains);
  });
}

/// Whether [host] is a listed domain or a subdomain of one.
///
/// Domain boundaries matter: `bad.example.evil.test` and `notbad.example`
/// do not match `bad.example`. Entries are hosts, not complete URLs.
bool isBlockedHost(String host, Iterable<String> blockedDomains) {
  final normalised = _normaliseHost(host);
  return blockedDomains.any((entry) {
    final domain = _normaliseHost(entry);
    return domain.isNotEmpty &&
        (normalised == domain || normalised.endsWith('.$domain'));
  });
}

String _normaliseHost(String host) =>
    host.trim().toLowerCase().replaceFirst(RegExp(r'\.$'), '');

bool _overlaps(Match first, Match second) =>
    first.start < second.end && second.start < first.end;

const _domainPattern =
    r'(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}';
final _domain = RegExp('^$_domainPattern\$', caseSensitive: false);
final _ipv4 = RegExp(r'^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$');
final _httpLinks = RegExp(
  r'''https?://[^\s<>"'()[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069]+''',
  caseSensitive: false,
);
final _bareLinks = RegExp(
  '$_domainPattern'
  r'''\.?(?::[0-9]{1,5})?(?:[/?#][^\s<>"'()[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069]*)?''',
  caseSensitive: false,
);
final _emails = RegExp(
  r'''[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@'''
  '$_domainPattern',
  caseSensitive: false,
);
final _linkStarts = RegExp(
  r'''(?:[a-z][a-z0-9+.-]*:[/\\]+|www\.)[^\s<>"'()[\]{},;،]+''',
  caseSensitive: false,
);
final _dottedWords = RegExp(
  r'[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)+',
  unicode: true,
);
// Hebrew and Arabic attach words like "in" to the address: "ב-gov.il".
final _attachedPrefix = RegExp(
  r'^[\u05D0-\u05EA\u0620-\u064A]+-?(?=[a-zA-Z0-9])',
);
final _notAscii = RegExp(r'[^\x00-\x7F]');
final _hostContinuation = RegExp(r'[a-z0-9_.@/\\-]', caseSensitive: false);
final _trailingPunctuation = RegExp(r'[.!?:…]+$');
