import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'link_finder.dart';
import 'sms_filter.dart';

/// Refines a locally safe incoming SMS using the optional reputation service.
/// Local blocks and saved contacts never need a request.
class ReputationFilter {
  ReputationFilter._(this._endpoint, this._timeout);

  /// Creates a filter for an HTTPS base URL. Empty configuration leaves the
  /// existing offline filter active. An invalid configured endpoint behaves
  /// like an unavailable server. Loopback HTTP is available to tests.
  static ReputationFilter? fromEndpoint(
    String address, {
    Duration timeout = const Duration(milliseconds: 650),
    bool allowLoopbackHttp = false,
  }) {
    if (address.isEmpty) return null;
    final uri = Uri.tryParse(address);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !(uri.scheme == 'https' ||
            (allowLoopbackHttp &&
                uri.scheme == 'http' &&
                uri.host == '127.0.0.1'))) {
      return ReputationFilter._(null, timeout);
    }
    return ReputationFilter._(uri.resolve('/check'), timeout);
  }

  final Uri? _endpoint;
  final Duration _timeout;

  static const _maxLinks = 4;
  static const _maxResponseBytes = 4096;

  /// An unknown, invalid or unreachable link makes the message suspicious.
  /// All requests share one budget regardless of the number of links.
  Future<Verdict> check(Sms sms, Verdict localVerdict) async {
    if (sms.isContact || localVerdict != Verdict.safe) return localVerdict;
    final links = findLinks(sms.body);
    if (links.isEmpty) return localVerdict;
    final endpoint = _endpoint;
    if (endpoint == null) return Verdict.suspicious;

    final client = HttpClient()..connectionTimeout = _timeout;
    final malicious = Completer<Verdict>();
    try {
      final lookups = links.take(_maxLinks).map((link) async {
        final result = await _lookup(client, endpoint, link);
        if (result == Verdict.malicious && !malicious.isCompleted) {
          malicious.complete(Verdict.malicious);
        }
        return result;
      });
      final all = Future.wait(lookups).then(
        (results) =>
            links.length <= _maxLinks &&
                results.every((result) => result == Verdict.safe)
            ? Verdict.safe
            : Verdict.suspicious,
      );
      return await Future.any([
        malicious.future,
        all,
      ]).timeout(_timeout, onTimeout: () => Verdict.suspicious);
    } finally {
      client.close(force: true);
    }
  }

  Future<Verdict?> _lookup(HttpClient client, Uri endpoint, Uri link) async {
    if (link.authority.contains('@') ||
        InternetAddress.tryParse(link.host) != null ||
        link.toString().length > 2048 ||
        _localSuffix.hasMatch(link.host)) {
      return null;
    }
    try {
      final request = await client.postUrl(endpoint);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'url': link.toString()}));

      final response = await request.close();
      if (response.statusCode != HttpStatus.ok ||
          response.contentLength > _maxResponseBytes) {
        return null;
      }

      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > _maxResponseBytes) return null;
        bytes.add(chunk);
      }
      final body = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (body is! Map<String, dynamic>) return null;
      return switch (body['verdict']) {
        'safe' => Verdict.safe,
        'malicious' => Verdict.malicious,
        _ => null,
      };
    } on Exception {
      return null;
    }
  }
}

final _localSuffix = RegExp(r'\.(localhost|local|internal|lan|home|onion)$');
