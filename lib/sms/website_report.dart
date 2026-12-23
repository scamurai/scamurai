import 'dart:convert';
import 'dart:io';

import '../filter/link_finder.dart';

/// The names of the websites [text] links to, as the server accepts them:
/// no path, port or parameters, and no IP addresses or local names.
///
/// `findLinks` alone is not enough, because a name it finds may be private:
/// `john.smith` in `example.com/a,john.smith` or `john.smith#a@example.com`.
/// So each link and email address is first recognised as a whole, and only
/// the place of a website name is read. When in doubt a name is left out.
List<String> reportableWebsites(String text) => _websitesIn(text)
    .where((host) => host.length <= 253 && !_notPublic.hasMatch(host))
    .toSet()
    .toList();

Iterable<String> _websitesIn(String text) sync* {
  for (final part in _parts.allMatches(text)) {
    final authority = part.namedGroup('authority');
    final appLink = part.namedGroup('app');
    final word = part.namedGroup('word');
    final tail = part.namedGroup('tail') ?? '';
    if (authority != null) {
      yield* _websitesInAuthority(authority, part[0]!);
    } else if (appLink != null) {
      yield* _explicitWebsitesIn(appLink);
    } else if (word != null) {
      if (word.contains('.')) {
        // Readable or not, what comes after it belongs to the link.
        yield* findLinkHosts(word);
      } else if (_hebrewOrArabic.hasMatch(word) && tail.isNotEmpty) {
        // The "/" is not a path, as in "לחץ/י:example.com".
        yield* _websitesIn(tail.substring(1));
      } else {
        yield* _explicitWebsitesIn(tail);
      }
    }
  }
}

/// The links in [text] that start with `http://` or `https://`.
Iterable<String> _explicitWebsitesIn(String text) => _webLink
    .allMatches(text)
    .expand(
      (link) => _websitesInAuthority(link.namedGroup('authority')!, link[0]!),
    );

/// The website of [link], whose part before the path is [authority].
Iterable<String> _websitesInAuthority(String authority, String link) sync* {
  final end = authority.indexOf(_separator);
  if (end < 0) {
    yield* findLinkHosts('https://$authority');
  } else if (!authority.startsWith('[') && !authority.contains('@')) {
    // Two links with only a comma or bracket between them. With "[" it is an
    // IPv6 address, and with "@" the first part is a user name.
    yield* findLinkHosts('https://${authority.substring(0, end)}');
    yield* _websitesIn(link.substring(link.indexOf('://') + 3 + end));
  }
}

// The characters that end a link in `link_finder.dart`.
const _separators =
    r'''<>"'()\[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069''';
final _separator = RegExp('[$_separators]');
const _link = r'https?://(?<authority>[^\s/?#\\]*)(?:[/?#\\]\S*)?';
final _webLink = RegExp(_link, caseSensitive: false);

/// In this order: a web link, a link to an app, an email address, and any
/// other word with what follows it after a "/", "?" or "#".
final _parts = RegExp(
  '$_link|'
  r'(?<app>[a-z][a-z0-9+.-]*:[/\\]+\S*)|'
  r'(?:"[^"\s]*"|[^\s@<>()\[\],;:"،]+)@'
  '[^\\s@/?#$_separators]+\\.[^\\s@/?#$_separators]+(?:[/?#]\\S*)?|'
  '(?<word>(?:(?!https?://)[^\\s/?#:\\\\$_separators])*)(?::[0-9]+)?'
  r'(?<tail>[/?#\\]\S*)?',
  caseSensitive: false,
);
final _hebrewOrArabic = RegExp(r'^[\u0590-\u06FF]+$');
final _notPublic = RegExp(r'\.(localhost|local|internal|lan|home|onion|\d+)$');

/// Sends the names of reported websites to the server, and nothing else.
class WebsiteReporter {
  /// Creates the reporter for the server's base [address], the same one the
  /// website check uses. Only HTTPS is used, except for a server on this
  /// device when [allowLoopbackHttp] is set (tests).
  WebsiteReporter(
    String address, {
    this.timeout = const Duration(seconds: 10),
    bool allowLoopbackHttp = false,
  }) : _endpoint = _reportAddress(address, allowLoopbackHttp);

  /// How long to wait for the answer about one website.
  final Duration timeout;

  final Uri? _endpoint;

  static Uri? _reportAddress(String address, bool allowLoopbackHttp) {
    final uri = Uri.tryParse(address);
    if (uri == null || uri.host.isEmpty) return null;
    final secure =
        uri.scheme == 'https' ||
        (allowLoopbackHttp && uri.scheme == 'http' && uri.host == '127.0.0.1');
    return secure ? uri.resolve('/report') : null;
  }

  /// Reports [websites], which come from [reportableWebsites]. Throws when
  /// the server did not confirm every one of them.
  Future<void> send(List<String> websites) async {
    final endpoint = _endpoint;
    if (endpoint == null) throw StateError('No server to report to');
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      for (final website in websites) {
        await _sendOne(client, endpoint, website).timeout(timeout);
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _sendOne(HttpClient client, Uri endpoint, String website) async {
    final request = await client.postUrl(endpoint);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'hostname': website}));
    final response = await request.close();
    await response.drain<void>();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('The server answered ${response.statusCode}');
    }
  }
}
