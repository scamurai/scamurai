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
///
/// Words with a dot, like `ת.ז`, are not links: without `https://` or `www.`,
/// a word counts only when it ends like a website address.
bool hasUnreadableLink(String text) {
  if (hasUnreadableUrl(text)) return true;
  final readable = findLinkHosts(text);
  // Names inside a link that was read, like `/מסמך.pdf`, are not addresses.
  final rest = text.replaceAllMapped(
    _httpLinks,
    (match) => findLinks(match[0]!).isEmpty ? match[0]! : ' ',
  );
  return _dottedWords.allMatches(rest).any((match) {
    final address = match[0]!.replaceFirst(_attachedPrefix, '');
    // [findLinks] does not see an address after "ב-".
    if (!findLinkHosts(address).every(readable.contains)) return true;
    final ending = address.split('.').last.toLowerCase();
    if (ending.startsWith('xn--') || _otherEndings.contains(ending)) {
      return true;
    }
    return _notAscii.hasMatch(address) && _latinEnding.hasMatch(ending);
  });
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
  r'[\p{L}\p{M}\p{N}-]+(?:\.[\p{L}\p{M}\p{N}-]+)+',
  unicode: true,
);
// Hebrew and Arabic attach words like "in" to the address: "ב-gov.il".
final _attachedPrefix = RegExp(
  r'^[\u05D0-\u05EA\u0620-\u064A]+-?(?=[a-zA-Z0-9])',
);
final _notAscii = RegExp(r'[^\x00-\x7F]');
final _latinEnding = RegExp(r'^[a-z]{2}');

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
