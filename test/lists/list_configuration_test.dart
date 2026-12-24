import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/lists/signed_lists.dart';

void main() {
  // Loading packaged assets needs a binding, which also overrides HttpClient.
  // Keep this separate from the loopback download tests.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a release configuration loads the packaged list version', () async {
    final pair = await Ed25519().newKeyPair();
    final publicKey = await pair.extractPublicKey();
    const address = 'https://worker.example/lists/v1';
    final configured = await SignedLists.configured(
      Directory.systemTemp,
      address: address,
      key: base64Encode(publicKey.bytes),
      allowLoopbackHttp: false,
    );
    expect(configured, isNotNull);
    expect(configured!.endpoint.toString(), address);
    expect(configured.publicKey.bytes, publicKey.bytes);
    final version = jsonDecode(
      await File(SignedLists.versionAsset).readAsString(),
    );
    expect(configured.bundledVersion, version);
  });
}
