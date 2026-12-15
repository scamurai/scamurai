import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'link_finder.dart';
import 'sms_filter.dart';

/// Refines a locally safe incoming SMS using the optional reputation service.
/// Local blocks and saved contacts never need a request.
class ReputationFilter {
  ReputationFilter._(this._endpoint, this._timeout)
    : _client = HttpClient()..connectionTimeout = _timeout;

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
  // Reuse HTTPS connections across SMS to avoid repeating setup in the budget.
  final HttpClient _client;

  /// Closes the service when its owner no longer needs it.
  void close() => _client.close(force: true);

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

    final malicious = Completer<Verdict>();
    final lookups = links.take(_maxLinks).map((link) async {
      final result = await _lookup(endpoint, link);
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
    return Future.any([
      malicious.future,
      all,
    ]).timeout(_timeout, onTimeout: () => Verdict.suspicious);
  }

  Future<Verdict?> _lookup(Uri endpoint, Uri link) async {
    if (link.authority.contains('@') ||
        InternetAddress.tryParse(link.host) != null ||
        link.toString().length > 2048 ||
        _localSuffix.hasMatch(link.host)) {
      return null;
    }
    HttpClientRequest? pendingRequest;
    StreamIterator<List<int>>? bodyStream;
    var timedOut = false;

    Future<Verdict?> requestVerdict() async {
      try {
        final request = await _client.postUrl(endpoint);
        if (timedOut) {
          request.abort();
          return null;
        }
        pendingRequest = request;
        request.followRedirects = false;
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode({'url': link.toString()}));

        final response = await request.close();
        final chunks = StreamIterator(response);
        bodyStream = chunks;
        try {
          if (timedOut || response.contentLength > _maxResponseBytes) {
            return null;
          }
          final bytes = BytesBuilder(copy: false);
          while (await chunks.moveNext()) {
            final chunk = chunks.current;
            if (bytes.length + chunk.length > _maxResponseBytes) return null;
            bytes.add(chunk);
          }
          if (response.statusCode != HttpStatus.ok) return null;

          final body = jsonDecode(utf8.decode(bytes.takeBytes()));
          if (body is! Map<String, dynamic>) return null;
          return switch (body['verdict']) {
            'safe' => Verdict.safe,
            'malicious' => Verdict.malicious,
            _ => null,
          };
        } finally {
          await chunks.cancel();
        }
      } on Exception {
        return null;
      }
    }

    return requestVerdict().timeout(
      _timeout,
      onTimeout: () {
        timedOut = true;
        pendingRequest?.abort();
        unawaited(bodyStream?.cancel());
        return null;
      },
    );
  }
}

final _localSuffix = RegExp(r'\.(localhost|local|internal|lan|home|onion)$');
