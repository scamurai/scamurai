import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../filter/rules_sms_filter.dart';
import '../filter/whitelist.dart';

/// Both lists advance together. Rules, trusted websites and the user's own
/// choices are not replaced by a download.
class ListSnapshot {
  const ListSnapshot(this.version, this.domainsJson, this.sendersJson);

  final int version;
  final String domainsJson;
  final String sendersJson;

  /// Keep the original asset text when only the sender list changed.
  /// The inbox cleanup uses the exact rule file text to detect changes.
  String blocklistFor(String bundled) =>
      domainsJson == jsonEncode(jsonDecode(bundled)) ? bundled : domainsJson;
}

/// One writer (the Android update job), independent readers in the UI and SMS
/// engines. The only file shared between them is the complete signed envelope.
class SignedLists {
  SignedLists(this.file, this.endpoint, this.publicKey, this.bundledVersion);

  final File file;
  final Uri endpoint;
  final SimplePublicKey publicKey;
  final int bundledVersion;

  static const versionAsset = 'lib/lists/version.json';
  static const _maxBytes = 262144;
  static const _timeout = Duration(seconds: 12);

  /// Without a pinned key and an explicit download URL, use bundled data.
  static Future<SignedLists?> configured(
    Directory directory, {
    String address = const String.fromEnvironment('LIST_ENDPOINT'),
    String key = const String.fromEnvironment('LIST_PUBLIC_KEY'),
    bool allowLoopbackHttp = kDebugMode,
  }) async {
    final url = Uri.tryParse(address);
    if (url == null ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        url.path != '/lists/v1' ||
        !(url.scheme == 'https' ||
            (allowLoopbackHttp &&
                url.scheme == 'http' &&
                url.host == '127.0.0.1'))) {
      return null;
    }
    try {
      final bytes = _decode(key);
      if (bytes.length != 32) return null;
      final floor = int.parse(
        (await rootBundle.loadString(versionAsset)).trim(),
      );
      if (floor < 1) return null;
      return SignedLists(
        File('${directory.path}/signed-lists.json'),
        url,
        SimplePublicKey(bytes, type: KeyPairType.ed25519),
        floor,
      );
    } on Object {
      // A missing version asset must not prevent SMS delivery.
      return null;
    }
  }

  static Uint8List _decode(String field) {
    final bytes = base64Decode(field);
    if (base64Encode(bytes) != field) {
      throw const FormatException('Invalid base64');
    }
    return bytes;
  }

  Future<ListSnapshot> _verify(String body) async {
    if (jsonDecode(body) case {
      'payload': String data,
      'signature': String proof,
    }) {
      if (body != jsonEncode({'payload': data, 'signature': proof})) {
        throw const FormatException('Invalid envelope');
      }
      final payload = _decode(data);
      final signature = _decode(proof);
      if (signature.length != 64 ||
          !await Ed25519().verify(
            payload,
            signature: Signature(signature, publicKey: publicKey),
          )) {
        throw const FormatException('Invalid signature');
      }
      // Verify the exact bytes the publisher signed before trusting even
      // the version. Reuse the same parsers as the bundled lists.
      if (jsonDecode(utf8.decode(payload)) case {
        'version': int version,
        'blockedDomains': List domains,
        'trustedSenders': List senders,
      } when version > 0 && version <= 9007199254740991 && domains.isNotEmpty) {
        final blocks = jsonEncode(domains);
        final trusted = jsonEncode(senders);
        RulesSmsFilter.fromJson('[]', blocks);
        BundledWhitelist.fromJson(trusted, '[]');
        return ListSnapshot(version, blocks, trusted);
      }
    }
    throw const FormatException('Invalid list');
  }

  ListSnapshot? _active;
  String? _verifiedBody;

  Future<void> _readCache() async {
    try {
      if (await file.length() > _maxBytes) {
        throw const FormatException('Invalid cache size');
      }
      final body = await file.readAsString();
      if (body == _verifiedBody) return;
      final next = await _verify(body);
      _verifiedBody = body;
      if (next.version > (_active?.version ?? bundledVersion)) {
        _active = next;
      }
    } on PathNotFoundException {
      // On first install only the bundled lists exist.
    }
  }

  /// Recheck a changed cache in each engine, never hit the network on SMS.
  /// A new APK may already include a newer list than the one on disk.
  Future<ListSnapshot?> current() async {
    try {
      await _readCache();
    } on Object {
      // An unreadable cache must never interrupt incoming messages.
    }
    return _active;
  }

  /// Called only by the update job. The old file remains available to readers
  /// until a complete, strictly newer download is flushed and renamed.
  Future<bool> refresh() async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final body = await _download(client).timeout(_timeout);
      final next = await _verify(body);
      // If disk I/O fails, the installed version is unknown. Do not overwrite
      // a potentially newer file. An invalid signature from an old key, on
      // the other hand, cannot be used by this build and can be replaced.
      try {
        await _readCache();
      } on FormatException {
        // Keep the bundled or last verified version as the floor.
      }
      if (next.version <= (_active?.version ?? bundledVersion)) return false;
      final draft = File('${file.path}.tmp');
      await draft.writeAsString(body, flush: true);
      await draft.rename(file.path);
      _verifiedBody = body;
      _active = next;
      return true;
    } on Object {
      // No user data or server responses in logs. Try again next hour.
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _download(HttpClient client) async {
    final request = await client.getUrl(endpoint);
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok ||
        response.contentLength > _maxBytes) {
      throw const FormatException('List unavailable');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (chunk.length + bytes.length > _maxBytes) {
        throw const FormatException('List too large');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }
}
