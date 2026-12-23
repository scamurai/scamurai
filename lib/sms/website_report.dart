import 'dart:convert';
import 'dart:io';

import '../filter/link_finder.dart';

/// The names of the websites [text] links to, as the server accepts them:
/// no path, port or parameters, and no IP addresses or local names.
///
/// Everything after a website name is cut off before looking for the next
/// one. Otherwise a part of the path that looks like an address, as in
/// `example.com/a,john.smith`, would be sent as a website.
List<String> reportableWebsites(String text) => {
  for (final word in text.split(_whitespace)) ..._websitesIn(word),
}.where((host) => host.length <= 253 && !_notPublic.hasMatch(host)).toList();

Iterable<String> _websitesIn(String word) {
  final hosts = findLinkHosts(_beforePath.stringMatch(word)!);
  // The first "/" was not a path, as in "לחץ/י:example.com".
  return hosts.isEmpty ? findLinkHosts(word).take(1) : hosts;
}

final _whitespace = RegExp(r'\s+');
final _beforePath = RegExp(r'^(?:://|[^/?#])*');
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
