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
  // Neither a domain nor an IPv4 address can occur without a dot.
  if (!text.contains('.')) return const [];
  final emails = text.contains('@')
      ? _emails.allMatches(text).toList()
      : const <RegExpMatch>[];
  final links = <Uri>{};
  // Read the outer URL first, whether or not it has a scheme. A second
  // https:// in its path or query must not replace the outer hostname.
  for (final match in _urls.allMatches(text)) {
    final hasScheme = match[1] != null;
    if (!hasScheme) {
      if (emails.any((email) => _overlaps(match, email))) continue;
      // Do not accept a suffix of a malformed host or an unsupported scheme.
      if (match.start > 0 &&
          _hostContinuation.hasMatch(text[match.start - 1])) {
        continue;
      }
      if (match.end < text.length &&
          _hostContinuation.hasMatch(text[match.end])) {
        continue;
      }
    }
    final value = match[0]!.replaceFirst(_trailingPunctuation, '');
    final uri = Uri.tryParse(hasScheme ? value : 'https://$value');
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
///
/// Words with a dot, like `ת.ז`, are not links: without `https://` or `www.`,
/// a word counts only when it ends like a website address.
bool hasUnreadableLink(String text) {
  // The trusted-site fallback and the "Checked" label must respect the
  // same uncertainty as the reputation check, even beside a trusted URL.
  final redacted = _hideEmailNames(text);
  if (redacted.ambiguous || hasWebsiteAfterAt(redacted.text)) return true;
  // An address in a path or query is not a second link. Keep the bare
  // hostname so attached prefixes and malformed addresses are still checked.
  final rest = redacted.text.replaceAllMapped(_urls, (match) {
    final value = match[0]!;
    if (match[1] != null) return findLinks(value).isEmpty ? value : ' ';
    final tail = value.indexOf(_delimiter);
    return tail < 0 ? value : value.substring(0, tail);
  });
  if (hasUnreadableUrl(rest)) return true;
  final readable = findLinkHosts(redacted.text);
  return _dottedWords.allMatches(rest).any((match) {
    if (_isEmailOrHandle(rest, match)) return false;
    final address = match[0]!.replaceFirst(_attachedPrefix, '');
    // [findLinks] does not see an address after "ב-".
    if (!findLinkHosts(address).every(readable.contains)) return true;
    return _bareInternationalHost(
      address,
      hasUrlSyntax: _addressSuffix.matchAsPrefix(rest, match.end) != null,
    );
  });
}

/// Whether [text] has a website written right after an `@`, such as
/// `info@secure-pay.example/login`. It looks like an email address, but a
/// path, a query, a fragment or a port only belongs to a website.
///
/// Ordinary addresses and handles do not count, and neither does an `@`
/// inside a web address, such as `www.example.com/@dana.cohen/video`.
///
/// Characters that nobody sees do not change the answer. The text is also
/// checked as it is, because a direction mark can end one link before another.
bool hasWebsiteAfterAt(String text) =>
    _mailSeparator.hasMatch(text) &&
    (_hasWebsiteAfterAt(text) ||
        _hasWebsiteAfterAt(text.replaceAll(_hiddenCharacters, '')));

bool _hasWebsiteAfterAt(String text) {
  final websites = _websitesAfterAt
      .allMatches(text)
      .where((match) => !_priceOrAbbreviation.hasMatch(match[1]!))
      .toList();
  if (websites.isEmpty) return false;
  final urls = _urls.allMatches(text).toList();
  return !websites.every(
    (website) => urls.any((url) => _isInsideUrl(text, url, website.start)),
  );
}

/// Whether the `@` at [position] is in the path or query of [url], or in the
/// user information of a link that [findLinks] reads anyway.
bool _isInsideUrl(String text, RegExpMatch url, int position) {
  if (position <= url.start || position >= url.end) return false;
  if (url[1] != null) return true;
  // Without https://, "dana.cohen/work@" can also be the name of a mailbox.
  final before = text.substring(url.start, position);
  return before.endsWith('/') || _webNavigation.hasMatch(before);
}

/// Like [hasUnreadableLink], but only for what is clearly meant as a link: it
/// starts with a scheme such as `https://`, or with `www.`.
bool hasUnreadableUrl(String text) =>
    _linkStarts.allMatches(text).any((m) => findLinks(m[0]!).isEmpty);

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
final _delimiter = RegExp(r'[/?#]');
const _urlCharacters =
    r'''[^\s<>"'()[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069]''';
final _urls = RegExp(
  '(https?://)$_urlCharacters+|'
  '$_domainPattern'
  r'\.?(?::[0-9]{1,5})?'
  '(?:[/?#]$_urlCharacters*)?',
  caseSensitive: false,
);
const _emailName = r'''[a-z0-9.!#$%&'*+/=?^_`{|}~-]+''';
final _emails = RegExp('$_emailName@$_domainPattern', caseSensitive: false);
final _linkStarts = RegExp(
  r'''(?:[a-z][a-z0-9+.-]*:[/\\]+|www\.)[^\s<>"'()[\]{},;،]+''',
  caseSensitive: false,
);
final _dottedWords = RegExp(
  r'[\p{L}\p{M}\p{N}-]+(?:\.[\p{L}\p{M}\p{N}-]+)+',
  unicode: true,
);
// Hebrew and Arabic attach words like "in" to the address: "ב-gov.il".
final _attachedPrefix = RegExp(
  r'^[\u05D0-\u05EA\u0620-\u064A]+-?(?=[a-zA-Z0-9])',
);
final _notAscii = RegExp(r'[^\x00-\x7F]');

/// The website endings that are not in Latin letters, from IANA's list of
/// top-level domains (as in the npm package `tlds` 1.261.0).
final _otherEndings = _otherEndingList.split(' ').toSet();
const _otherEndingList =
    'vermögensberater vermögensberatung ελ ευ бг бел дети ею католик '
    'ком мкд мон москва онлайн орг рус рф сайт срб укр қаз հայ ישראל '
    'קום ابوظبي ارامكو الاردن البحرين الجزائر السعودية العليان المغرب '
    'امارات ایران بارت بازار بيتك بھارت تونس سودان سورية شبكة عراق عرب '
    'عمان فلسطين قطر كاثوليك كوم مصر مليسيا موريتانيا موقع همراه '
    'پاکستان ڀارت कॉम नेट भारत भारतम् भारोत संगठन বাংলা ভারত ভাৰত ਭਾਰਤ '
    'ભારત ଭାରତ இந்தியா இலங்கை சிங்கப்பூர் భారత్ ಭಾರತ ഭാരതം ලංකා คอม ไทย '
    'ລາວ გე みんな アマゾン クラウド グーグル コム ストア セール ファッション ポイント 世界 中信 中国 中國 中文网 '
    '亚马逊 企业 佛山 信息 健康 八卦 公司 公益 台湾 台灣 商城 商店 商标 嘉里 嘉里大酒店 在线 大拿 天主教 娱乐 家電 '
    '广东 微博 慈善 我爱你 手机 招聘 政务 政府 新加坡 新闻 时尚 書籍 机构 淡马锡 游戏 澳門 点看 移动 组织机构 网址 '
    '网店 网站 网络 联通 谷歌 购物 通販 集团 電訊盈科 飞利浦 食品 餐厅 香格里拉 香港 닷넷 닷컴 삼성 한국';

final _hostContinuation = RegExp(r'[a-z0-9_.@/\\-]', caseSensitive: false);
final _trailingPunctuation = RegExp(r'[.!?:…]+$');

// Find where private text begins *before* looking for hosts. The offline
// finder can otherwise recognise e.g. an email value in a query as a site.
final _words = RegExp(r'\S+');
final _web = RegExp(r'https?://', caseSensitive: false);
final _app = RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false);
final _webOrDelimiter = RegExp(r'https?://|[/?#]', caseSensitive: false);
final _linkBoundary = RegExp(
  r'''[<>"'()\[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069]''',
);
final _leadingWrappers = RegExp('^${_linkBoundary.pattern}+');
final _priceOrAbbreviation = RegExp(
  r'^(?:\d+\.\d+|\p{L}\.\p{L})$',
  unicode: true,
);

/// Ignore the slashes in a scheme. A link can also be pasted immediately
/// after a question, price or abbreviation, e.g. "3.90/https://example.com".
int _tailStart(String word) {
  for (final part in _webOrDelimiter.allMatches(word)) {
    if (part.end - part.start > 1) continue;
    if (_web.matchAsPrefix(word, part.end) != null) {
      final before = word.substring(0, part.start);
      if ((!before.contains('.') && !before.contains('://')) ||
          _priceOrAbbreviation.hasMatch(before)) {
        continue;
      }
    }
    return part.start;
  }
  return word.length;
}

// Run this only on the public part. Text after a host can be in any language.
// A non-ASCII dot between labels must not expose an ASCII suffix.
final _alternateDot = RegExp(r'[\u3002\uff0e\uff61]');
final _labelSeparator = RegExp(
  r'[\p{L}\p{N}-][\u3002\uff0e\uff61][\p{L}\p{N}-]',
  unicode: true,
);
final _punycode = RegExp(r'(?:^|\.)xn--', caseSensitive: false);
final _explicitHost = RegExp(
  r'''(?:https?://|www\.)([^\s/?#<>"'()\[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069]+)''',
  caseSensitive: false,
);
final _preposition = RegExp(r'^[בלמוכש]-?(?=[a-zA-Z0-9])');

// A port, slash or non-empty query/fragment makes the intent clearer than
// a dot alone. A lone question mark can also end an ordinary sentence.
final _addressSuffix = RegExp(r'\.?(?::[0-9]|/|[?#]\S)');
const _commonEndings = {
  'com',
  'net',
  'org',
  'il',
  'co',
  'io',
  'edu',
  'gov',
  'info',
  'biz',
  'xyz',
};
final _latinLetter = RegExp(r'[A-Za-z]');
final _cyrillicOrGreek = RegExp(
  r'[\p{Script=Cyrillic}\p{Script=Greek}]',
  unicode: true,
);

bool _isEmailOrHandle(String text, Match match) =>
    match.start > 0 && text[match.start - 1] == '@' ||
    match.end < text.length && text[match.end] == '@';

// A bare word followed by a dot and a brand or file extension is ambiguous
// (מוכנה.Partner, קבלה.docx). Require evidence of a hostname before holding
// it. Hebrew and Arabic prefixes on English words are common in prose.
// Latin letters mixed with Cyrillic or Greek can disguise a link (pay.сom).
bool _bareInternationalHost(String host, {required bool hasUrlSyntax}) {
  if (_punycode.hasMatch(host)) return true;
  if (!_notAscii.hasMatch(host) || _priceOrAbbreviation.hasMatch(host)) {
    return false;
  }
  if (hasUrlSyntax) return true;
  final labels = host.split('.');
  final ending = labels.last.toLowerCase();
  return _commonEndings.contains(ending) ||
      _otherEndings.contains(ending) ||
      (labels.length > 2 && _latinLetter.hasMatch(ending)) ||
      // Never look up an ASCII fragment of a longer name (cher.example
      // inside bücher.example), even if its ending is uncommon.
      _urls.hasMatch(host) ||
      labels.any(
        (label) =>
            _latinLetter.hasMatch(label) && _cyrillicOrGreek.hasMatch(label),
      );
}

bool _internationalHost(
  String head, {
  required String tail,
  required bool offline,
}) {
  if (!_notAscii.hasMatch(head) && !head.toLowerCase().contains('xn--')) {
    return false;
  }
  if (_labelSeparator.hasMatch(head)) return true;
  for (final match in _explicitHost.allMatches(head)) {
    final host = match[1]!.split('@').last;
    if (_notAscii.hasMatch(host) || _punycode.hasMatch(host)) return true;
  }
  // Match names only in the head. Check for a port or navigation immediately
  // after a match, including after a trailing DNS dot.
  final word = '$head$tail';
  for (final match in _dottedWords.allMatches(head)) {
    if (head.startsWith('://', match.end) || _isEmailOrHandle(head, match)) {
      continue;
    }
    // Keep the existing offline interpretation of attached prepositions.
    // Never send a shortened hostname to the reputation service.
    final host = offline ? match[0]!.replaceFirst(_preposition, '') : match[0]!;
    if (_bareInternationalHost(
      host,
      hasUrlSyntax: _addressSuffix.matchAsPrefix(word, match.end) != null,
    )) {
      return true;
    }
  }
  return false;
}

/// Whether a message includes an international hostname. In offline text a
/// preposition can introduce a bare link, as in לgov.il. A server lookup
/// must never infer an ASCII suffix from a possibly mixed-script host.
bool hasInternationalHostname(String text) {
  if (!_notAscii.hasMatch(text) && !text.toLowerCase().contains('xn--')) {
    return false;
  }
  for (final part in _webParts(text)) {
    if (_internationalHost(part.head, tail: part.tail, offline: true)) {
      return true;
    }
  }
  return false;
}

Iterable<({String head, String tail})> _webParts(String text) sync* {
  for (final match in _words.allMatches(text)) {
    var word = match[0]!;
    if (!word.contains('.') &&
        !word.contains('://') &&
        !_alternateDot.hasMatch(word)) {
      continue;
    }
    // In an app URI only an explicit embedded web URL is a lookup target.
    // Its own query and path are private, just like any other web URL.
    word = word.replaceFirst(_leadingWrappers, '');
    if (_app.hasMatch(word) && _web.matchAsPrefix(word, 0) == null) {
      final embedded = _web.firstMatch(word);
      if (embedded == null) {
        yield (head: '', tail: '');
        continue;
      }
      word = word.substring(embedded.start);
    }
    final cut = _tailStart(word);
    final head = word.substring(0, cut);
    yield (head: head, tail: word.substring(cut));
  }
}

// A mailbox name can contain #, / or ?. Hide the name before splitting
// words or trimming navigation, or dana.cohen#work@example.com becomes
// a lookup for dana.cohen. Leave the @ to protect the mail domain too.
final _mailSeparator = RegExp(r'[@＠﹫]|%40');
// Direction marks, zero-width spaces and other format characters, and the
// marks that only choose how the character before them is drawn.
final _hiddenCharacters = RegExp(
  r'[\p{Cf}\u034F\uFE00-\uFE0F]',
  unicode: true,
);
// The end of an email address can meet a question mark or a phone number
// ("a@example.com?" or "a@example.com:03-1234567"). Neither is navigation.
// A port does not start with 0, unless a path shows that it is one.
final _websitesAfterAt = RegExp(
  r'(?:[@＠﹫]|%40)([\p{L}\p{M}\p{N}-]+(?:\.[\p{L}\p{M}\p{N}-]+)+)'
  r'\.?(?::[1-9][0-9]{0,4}(?![0-9\u05BE\u2010-\u2015\u2212-])|'
  r':[0-9]+[/?#]|/|[?#][\p{L}\p{N}%_&=/-])',
  unicode: true,
);
final _mailboxName = RegExp(
  r'(^|\s|'
  '${_linkBoundary.pattern}'
  r'|:(?![0-9]+[/?#\s]))'
  r'(mailto:\s*)?'
  r'("(?:[^"\\]|\\.)*"|(?!//)'
  '$_emailName)'
  r'(?:\s*\([^()]*\))?\s*(?:[@＠﹫]|%40)\s*',
  caseSensitive: false,
);
// A web path can contain a handle, or a query can carry a whole email.
// A mailto URI always identifies a mailbox, even if it starts with www.
final _webNavigation = RegExp(
  r'^(?:www\.[\w.-]+(?:[/?]|$)|[\w.-]+(?:/[^?#]*)?\?[^#]*=|[\w.-]+/$)',
  caseSensitive: false,
);

// Redact broadly for privacy, but only trust an ordinary, complete mailbox.
// Accept the same wrappers and direction marks as links. A colon can end
// a sentence, but a port or a suffix such as @example.com_bad is ambiguous.
final _ordinaryMailbox = RegExp(
  r'(?:mailto:)?[a-z0-9_%+-]+(?:\.[a-z0-9_%+-]+)*@'
  '$_domainPattern'
  r'(?=\.?(?:$|[\s!?؟…]|:(?:\s|$)|'
  '${_linkBoundary.pattern}))',
  caseSensitive: false,
);
final _possibleLink = RegExp(_domainPattern, caseSensitive: false);

({String text, bool ambiguous}) _hideEmailNames(String text) {
  if (!_mailSeparator.hasMatch(text)) return (text: text, ambiguous: false);
  var ambiguous = false;
  final redacted = text.replaceAllMapped(_mailboxName, (match) {
    final boundary = match[1]!;
    final start = match.start + boundary.length;
    if (_ordinaryMailbox.matchAsPrefix(text, start) == null) {
      if (match[2] == null && _webNavigation.hasMatch(match[3]!)) {
        return match[0]!;
      }
      // A link can appear anywhere in the removed text, even in a comment
      // such as "OK (secure-pay.example/login) @support".
      if (_possibleLink.hasMatch(match[0]!)) ambiguous = true;
    }
    return '$boundary@';
  });
  return (text: redacted, ambiguous: ambiguous);
}

/// Returns the public parts of the links in [text]. A null result means an
/// international hostname was present and no network request may be made.
({List<Uri> links, bool canTrustAll})? scanLinkHosts(String text) {
  final links = <Uri>[];
  final redacted = _hideEmailNames(text);
  var canTrustAll = !redacted.ambiguous && !hasWebsiteAfterAt(redacted.text);
  for (final part in _webParts(redacted.text)) {
    final (:head, :tail) = part;
    if (head.isEmpty) {
      canTrustAll = false;
      continue;
    }
    if (_internationalHost(head, tail: tail, offline: false)) {
      return null;
    }
    // A broken address must not be repaired into a different lookup by
    // trimming punctuation from the end of its authority.
    if (tail.isNotEmpty && (head.endsWith('..') || head.endsWith(')'))) {
      canTrustAll = false;
      continue;
    }
    final found = findLinks(head);
    links.addAll(found);
    if (head.contains('://[') ||
        (found.isEmpty && (head.contains('://') || head.startsWith('www.')))) {
      canTrustAll = false;
    }
    if (tail.isEmpty) continue;

    // Punctuation can introduce another link or just be part of the URL.
    // Keep the whole tail local in either case.
    final boundary = tail.indexOf(_linkBoundary);
    if (boundary >= 0) {
      final rest = tail.substring(boundary + 1);
      if (_web.hasMatch(rest) ||
          (rest.contains('.') && findLinks(rest).isNotEmpty)) {
        canTrustAll = false;
      }
    }
  }
  return (links: links, canTrustAll: canTrustAll);
}
