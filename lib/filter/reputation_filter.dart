import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'link_finder.dart';
import 'sms_filter.dart';
import 'whitelist.dart';

export 'whitelist.dart' show isSharedLinkHost;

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

  static const _maxHosts = 4;
  static const _maxResponseBytes = 4096;

  /// An unknown, invalid or unreachable link makes the message suspicious.
  /// All requests share one budget regardless of the number of links.
  Future<Verdict> check(Sms sms, Verdict localVerdict) async {
    if (sms.isContact || localVerdict != Verdict.safe) return localVerdict;
    final List<Uri> links;
    bool canTrustAll;
    try {
      final scan = scanLinkHosts(sms.body);
      if (scan == null) return Verdict.suspicious;
      links = scan.links;
      canTrustAll = scan.canTrustAll;
    } on FormatException {
      return Verdict.suspicious;
    }
    if (links.isEmpty) return canTrustAll ? localVerdict : Verdict.suspicious;
    final endpoint = _endpoint;
    if (endpoint == null) return Verdict.suspicious;

    // Check each link's transport before deduplicating the hostnames.
    final hosts = <String>{};
    for (final link in links) {
      if (link.userInfo.isNotEmpty ||
          link.host.length > 253 ||
          _localOrNumericSuffix.hasMatch(link.host) ||
          link.port < 1 ||
          link.port > 65535) {
        canTrustAll = false;
        continue;
      }
      if (link.scheme != 'https' || link.port != 443) {
        canTrustAll = false;
      }
      // Still look up these hosts so a malicious verdict takes precedence.
      hosts.add(link.host);
    }

    final malicious = Completer<Verdict>();
    final lookups = hosts.take(_maxHosts).map((host) async {
      final result = await _lookup(endpoint, host);
      if (result == Verdict.malicious && !malicious.isCompleted) {
        malicious.complete(Verdict.malicious);
      }
      return result;
    });
    final all = Future.wait(lookups).then((results) {
      // The last response can complete both futures in the same turn.
      if (malicious.isCompleted) return Verdict.malicious;
      return canTrustAll &&
              hosts.length <= _maxHosts &&
              results.every((result) => result == Verdict.safe) &&
              !hosts.any(isSharedLinkHost)
          ? Verdict.safe
          : Verdict.suspicious;
    });
    return Future.any([
      malicious.future,
      all,
    ]).timeout(_timeout, onTimeout: () => Verdict.suspicious);
  }

  /// Asks the server about one website: safe, malicious, or null when nobody
  /// knows, also when the server cannot be reached in time.
  ///
  /// [hostname] is only a name. For anything else, such as a whole link,
  /// nothing is sent and the answer is null.
  Future<Verdict?> checkWebsite(String hostname) async {
    final name = hostname.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    final endpoint = _endpoint;
    if (endpoint == null ||
        name.length > 253 ||
        !_onlyName.hasMatch(name) ||
        _localOrNumericSuffix.hasMatch(name)) {
      return null;
    }
    return _lookup(endpoint, name);
  }

  Future<Verdict?> _lookup(Uri endpoint, String hostname) async {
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
        request.write(jsonEncode({'hostname': hostname}));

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

// findLinks accepts ASCII domains and dotted IPv4 literals.
final _localOrNumericSuffix = RegExp(
  r'\.(localhost|local|internal|lan|home|onion|\d+)$',
);

final _onlyName = RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$');
