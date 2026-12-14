import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/hidden_store.dart';

/// Stands in for `HiddenStoreCipher.kt`: reversible, and like the real one
/// its output never starts with `{`. A line it did not make opens as null.
const _channel = MethodChannel('test/hidden_cipher');
String _seal(String line) => 'S:${base64Encode(utf8.encode(line))}';
String? _open(String line) =>
    line.startsWith('S:') ? utf8.decode(base64Decode(line.substring(2))) : null;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File file;
  late HiddenStore store;

  BlockedSms sms(String body) => BlockedSms(
    sender: '+972500000001',
    body: body,
    timestamp: DateTime(2026, 12, 13, 9),
    verdict: 'malicious',
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_hidden');
    file = File('${dir.path}/${HiddenStore.fileName}');
    store = HiddenStore(file, cipher: _channel);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          return switch (call.method) {
            'sealHidden' => _seal(call.arguments as String),
            'openHidden' => [
              for (final line in call.arguments as List) _open(line as String),
            ],
            _ => throw MissingPluginException(),
          };
        });
  });

  tearDown(() => dir.delete(recursive: true));

  test('records are not readable in the file, but are through the '
      'store', () async {
    await store.add(sms('pay now http://bad.example'));
    await store.add(sms('שלמו עכשיו'));

    final raw = await file.readAsString();
    expect(raw, isNot(contains('bad.example')));
    expect(raw, isNot(contains('+972500000001')));
    expect(raw.trim().split('\n'), hasLength(2));

    final read = await store.all();
    expect(read.map((b) => b.body), [
      'pay now http://bad.example',
      'שלמו עכשיו',
    ]);
    expect(read.first.sender, '+972500000001');
    expect(read.first.timestamp, DateTime(2026, 12, 13, 9));
    expect(read.first.verdict, 'malicious');
  });

  test('plain lines from an older version are read, then sealed '
      'in place and in order', () async {
    await HiddenStore(file).add(sms('old one'));
    await store.add(sms('new one'));
    expect((await store.all()).map((b) => b.body), ['old one', 'new one']);
    expect(await file.readAsString(), contains('old one'));

    await store.sealPlainLines();
    expect(await file.readAsString(), isNot(contains('old one')));
    expect((await store.all()).map((b) => b.body), ['old one', 'new one']);
    expect(File('${file.path}.tmp').existsSync(), isFalse);
  });

  test('a line that cannot be decrypted is skipped, not fatal', () async {
    await store.add(sms('first'));
    await file.writeAsString('not-ours\n', mode: FileMode.append);
    await store.add(sms('third'));
    expect((await store.all()).map((b) => b.body), ['first', 'third']);
  });

  test('a failing cipher does not write the message plain', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _channel,
          (call) async => throw PlatformException(code: 'KeyStoreException'),
        );
    await expectLater(
      store.add(sms('secret')),
      throwsA(isA<PlatformException>()),
    );
    expect(file.existsSync(), isFalse);
  });
}
