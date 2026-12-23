import 'dart:convert';
import 'dart:io';

import '../filter/link_finder.dart';

/// The names of the websites [text] links to, as the server accepts them:
/// no path, port or parameters, and no IP addresses or local names.
///
/// `findLinks` alone is not enough, because a name it finds may be private:
/// `john.smith` in `example.com/a,john.smith` or `john.smith#a@example.com`.
/// So only the places where a website name belongs are read: after
/// `https://`, and a word that is nothing but a name. When in doubt a name is
/// left out; the message can then still be used to block its sender.
List<String> reportableWebsites(String text) => _chunks
    .allMatches(
      text.replaceAll(_emailNamePart, '@').replaceAll(_emailLink, ' '),
    )
    .expand((chunk) => _websitesIn(chunk[0]!))
    .where((host) => host.length <= 253 && !_notPublic.hasMatch(host))
    .toSet()
    .toList();

Iterable<String> _websitesIn(String chunk) sync* {
  final mayBeEmail = chunk.contains(_at);
  for (final part in _parts.allMatches(chunk)) {
    final authority = part.namedGroup('authority');
    final appLink = part.namedGroup('app');
    final word = part.namedGroup('word') ?? '';
    // What comes after a word belongs to it, readable or not.
    final tail = part.namedGroup('tail') ?? '';
    if (authority != null) {
      yield* _websitesInAuthority(authority, part[0]!);
    } else if (appLink != null) {
      for (final link in _webLink.allMatches(appLink)) {
        yield* _websitesInAuthority(link.namedGroup('authority')!, link[0]!);
      }
    } else if (_hebrewOrArabic.hasMatch(word)) {
      // The "/" is not a path in "לחץ/י:example.com".
      final ending = _genderEnding.matchAsPrefix(tail);
      if (ending != null) yield* _websitesIn(tail.substring(ending.end));
    } else if (!mayBeEmail ||
        (_startsWithWww.hasMatch(word) && _pathOrQuery.hasMatch(tail))) {
      // In "www.example.com/?mail=a@example.org" the "@" is not the name's.
      final name = _onlyAName.firstMatch(word);
      if (name != null) yield* _host(name[1]!);
    }
  }
}

/// The website of [link], whose part before the path is [authority].
Iterable<String> _websitesInAuthority(String authority, String link) sync* {
  final end = authority.indexOf(_separator);
  if (end < 0) {
    yield* _host(authority.split(_at).last);
  } else if (!authority.startsWith('[') && !authority.contains(_at)) {
    // Two links with only a comma or bracket between them. With "[" it is an
    // IPv6 address, and with "@" the first part is a user name.
    yield* _host(authority.substring(0, end));
    yield* _websitesIn(link.substring(link.indexOf('://') + 3 + end));
  }
}

/// The website [name], without its port, or nothing when it is not one.
Iterable<String> _host(String name) =>
    findLinkHosts('https://${name.split(':').first}');

// The characters that end a link in `link_finder.dart`.
const _separators =
    r'''<>"'()\[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069''';
final _separator = RegExp('[$_separators]');
final _at = RegExp('@|＠|﹫|%40');

/// The part of an email address before the "@" that may have spaces: a name
/// in quotes, or a comment in brackets.
final _emailNamePart = RegExp(
  r'(?:"(?:\\.|[^"\\])*"|\([^()]*\))\s*(?:@|＠|﹫|%40)',
);

/// A link that writes to someone, so all of it is an address.
final _emailLink = RegExp(
  r'(?:mailto|sips?|xmpp):\s*\S*',
  caseSensitive: false,
);

/// The words of a text. The words around an "@" are one.
final _chunks = RegExp(r'\S+(?:\s*[@＠﹫]\s*\S*)*');

const _link = r'https?://(?<authority>[^\s/?#\\]*)(?:[/?#\\]\S*)?';
final _webLink = RegExp(_link, caseSensitive: false);

/// In this order: a web link, a link to an app, and any other word with what
/// follows it after a port, "/", "?" or "#".
final _parts = RegExp(
  '$_link|'
  r'(?<app>[a-z][a-z0-9+.-]*:[/\\]+\S*)|'
  '(?<word>(?:(?!https?://)[^\\s/?#:\\\\$_separators])*)(?::[0-9]+)?'
  r'(?<tail>[/?#\\]\S*)?',
  caseSensitive: false,
);

/// A whole word that is a website name, also in "ב-example.com" and before
/// the end of a sentence.
final _onlyAName = RegExp(
  r'^(?:[\u0590-\u06FF]+-)?([a-z0-9-]+(?:\.[a-z0-9-]+)+)[.!…]*$',
  caseSensitive: false,
);
final _startsWithWww = RegExp(
  r'^(?:[\u0590-\u06FF]+-)?www\.',
  caseSensitive: false,
);
final _pathOrQuery = RegExp('^[/?]');
final _hebrewOrArabic = RegExp(r'^[\u0590-\u06FF]+$');
final _genderEnding = RegExp(r'/[\u0590-\u06FF]{1,2}:');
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
