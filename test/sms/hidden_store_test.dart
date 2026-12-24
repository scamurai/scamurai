import 'dart:async';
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

  group('purgeExpired', () {
    final now = DateTime(2026, 12, 14, 12);
    // All received long ago: only when they were hidden counts.
    Future<void> hide(String body, Duration ago) => store.add(
      BlockedSms(
        sender: '+972500000001',
        body: body,
        timestamp: now.subtract(const Duration(days: 400)),
        verdict: 'malicious',
      ),
      now: now.subtract(ago),
    );
    Future<List<String>> bodies() async => [
      for (final sms in await store.all()) sms.body,
    ];

    test('deletes records hidden more than 30 days ago and keeps newer '
        'ones', () async {
      await hide('31 days', const Duration(days: 31));
      await hide('29 days', const Duration(days: 29));
      await hide('exactly 30 days', const Duration(days: 30));
      await hide('today', Duration.zero);

      expect(await store.purgeExpired(now: now), 1);
      expect(await bodies(), ['29 days', 'exactly 30 days', 'today']);
      expect(File('${file.path}.tmp').existsSync(), isFalse);
    });

    test('keeps an old message that was hidden today for 30 days', () async {
      await hide('old message', Duration.zero);

      expect(await store.purgeExpired(now: now), 0);
      final lastDay = now.add(const Duration(days: 30));
      expect(await store.purgeExpired(now: lastDay), 0);
      expect(await bodies(), ['old message']);
      final after = lastDay.add(const Duration(minutes: 1));
      expect(await store.purgeExpired(now: after), 1);
      expect(await bodies(), isEmpty);
    });

    test('applies to records the native fallback wrote, sealed or '
        'plain', () async {
      // The same JSON line SmsBackgroundEngine.hideFallback writes.
      String nativeLine(String body, Duration ago) => jsonEncode({
        'sender': '+972500000002',
        'body': body,
        'timestamp': now
            .subtract(const Duration(days: 400))
            .millisecondsSinceEpoch,
        'verdict': 'timeout',
        'hiddenAt': now.subtract(ago).millisecondsSinceEpoch,
      });
      await file.writeAsString(
        '${_seal(nativeLine('old sealed', const Duration(days: 40)))}\n'
        '${nativeLine('old plain', const Duration(days: 45))}\n'
        '${_seal(nativeLine('new sealed', const Duration(days: 1)))}\n'
        '${nativeLine('new plain', const Duration(days: 2))}\n',
      );

      expect(await store.purgeExpired(now: now), 2);
      expect(await bodies(), ['new sealed', 'new plain']);
    });

    test('records from an older version, without the time they were hidden, '
        'get 30 days from the first purge', () async {
      String oldLine(String body) => jsonEncode({
        'sender': '+972500000002',
        'body': body,
        'timestamp': now
            .subtract(const Duration(days: 400))
            .millisecondsSinceEpoch,
        'verdict': 'malicious',
      });
      await file.writeAsString(
        '${_seal(oldLine('sealed'))}\n${oldLine('plain')}\n',
      );

      expect(await store.purgeExpired(now: now), 0);
      expect(await bodies(), ['sealed', 'plain']);
      // Written back encrypted, also the plain one.
      expect(await file.readAsString(), isNot(contains('{')));

      // The second purge must not start the 30 days again.
      final later = now.add(const Duration(days: 20));
      expect(await store.purgeExpired(now: later), 0);
      final after = now.add(const Duration(days: 31));
      expect(await store.purgeExpired(now: after), 2);
    });

    test('keeps unreadable lines and leaves the file alone when nothing '
        'expired', () async {
      await hide('recent', const Duration(days: 3));
      await file.writeAsString('not-ours\n', mode: FileMode.append);
      final before = await file.readAsString();

      expect(await store.purgeExpired(now: now), 0);
      expect(await file.readAsString(), before);
    });

    test('does nothing when there is no file yet', () async {
      expect(await store.purgeExpired(now: now), 0);
      expect(file.existsSync(), isFalse);
    });
  });

  group('messages the native fallback hid', () {
    late Directory folder;

    /// What `SmsBackgroundEngine.hideFallback` does.
    void hideNatively(String name, String line) {
      folder.createSync();
      File('${folder.path}/$name.tmp')
        ..writeAsStringSync(line)
        ..renameSync('${folder.path}/$name${HiddenStore.fallbackEnding}');
    }

    String record(String body) => jsonEncode(sms(body).toJson());

    setUp(() {
      folder = Directory('${dir.path}/${HiddenStore.fallbackFolder}');
    });

    test('are read, removed and sealed like the others', () async {
      await store.add(sms('from Dart'));
      hideNatively('1', _seal(record('sealed')));
      hideNatively('2', record('plain'));
      expect((await store.all()).map((b) => b.body), [
        'from Dart',
        'sealed',
        'plain',
      ]);
      expect(folder.listSync(), isEmpty);
      expect(await store.remove(sms('sealed')), isTrue);

      hideNatively('3', record('late plain'));
      await store.sealPlainLines();
      expect(await file.readAsString(), isNot(contains('plain')));
      expect((await store.all()).map((b) => b.body), [
        'from Dart',
        'plain',
        'late plain',
      ]);
    });

    test('one that arrives while another is removed is not lost', () async {
      await store.add(sms('A'));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            final lines = [
              for (final line in call.arguments as List) _open(line as String),
            ];
            // After the file was read and before it is rewritten.
            if (!folder.existsSync()) hideNatively('1', record('B'));
            return lines;
          });
      expect(await store.remove(sms('A')), isTrue);
      expect((await store.all()).map((b) => b.body), ['B']);
    });

    test('are not doubled when the app stopped while taking one in, and a '
        'half-written one is left alone', () async {
      final line = _seal(record('once'));
      await file.writeAsString('$line\n');
      hideNatively('1', line);
      File('${folder.path}/2.tmp').writeAsStringSync('S:half');
      expect((await store.all()).map((b) => b.body), ['once']);
      expect(folder.listSync(), hasLength(1));
    });
  });

  group('picture messages', () {
    BlockedSms picture(String id) => BlockedSms(
      sender: '+972500000001',
      body: '',
      timestamp: DateTime(2026, 12, 13, 9),
      verdict: 'malicious',
      mms: id,
      hasFiles: true,
    );
    final pdu = Uint8List.fromList([1, 2, 3]);

    test('that look the same are told apart by their id', () async {
      await store.add(sms(''));
      for (final id in ['a', 'b', 'c']) {
        await store.add(picture(id), pdu: pdu);
      }
      expect(await store.removeMessage(picture('b')), isTrue);
      expect(await store.readMms('b'), isNull);
      expect(await store.remove(picture('c')), isTrue);
      expect(await store.readMms('c'), isNull);
      expect(await store.removeMessage(sms('')), isTrue);
      expect((await store.all()).single.mms, 'a');
      expect(await store.readMms('a'), pdu);
    });

    test('stay when records from an older version need several turns to get '
        'a time', () async {
      final old = [
        for (var i = 0; i < 120; i++) sms('$i'),
        picture('a'),
      ].map((record) => _seal(jsonEncode(record.toJson())));
      await store.add(picture('a'), pdu: pdu);
      await store.add(picture('gone'), pdu: pdu);
      await file.writeAsString(old.map((line) => '$line\n').join());
      expect(await store.purgeExpired(), 0);
      expect(await store.readMms('a'), pdu);
      expect(await store.readMms('gone'), isNull);
      expect(await store.all(), hasLength(121));
    });
  });

  test('a message hidden while another is removed is not lost', () async {
    await store.add(sms('released'));
    await Future.wait([
      store.remove(sms('released')),
      store.add(sms('arrived meanwhile')),
      store.purgeExpired(now: DateTime(2000)),
    ]);
    expect((await store.all()).map((b) => b.body), ['arrived meanwhile']);
  });

  test('a message is hidden while thousands are still being decrypted, and '
      'each is decrypted once', () async {
    await file.writeAsString(
      [
        for (var i = 0; i < 1000; i++)
          '${_seal(jsonEncode(sms('$i').toJson()))}\n',
      ].join(),
    );
    final paused = Completer<void>();
    final started = Completer<void>();
    var decrypted = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'sealHidden') {
            return _seal(call.arguments as String);
          }
          if (!started.isCompleted) started.complete();
          await paused.future;
          final lines = call.arguments as List;
          decrypted += lines.length;
          return [for (final line in lines) _open(line as String)];
        });
    final now = DateTime(2026, 12, 24);
    final purge = store.purgeExpired(now: now);
    await started.future;
    // Would wait for ever if it had to wait for the purge.
    await store.add(sms('scam that arrives now'), now: now);
    paused.complete();
    expect(await purge, 0);
    expect(await store.remove(sms('5')), isTrue);
    expect(await store.remove(sms('6')), isTrue);
    final kept = await store.all();
    expect(kept, hasLength(999));
    expect(kept.last.body, 'scam that arrives now');
    // The 1,000, the new one, and the 1,000 again with their date.
    expect(decrypted, 2001);
  });

  test('unreadable records do not hold up a new one, and are read when they '
      'can be again', () async {
    await file.writeAsString(
      [
        for (var i = 0; i < 151; i++)
          '${_seal(jsonEncode(sms('$i').toJson()))}\n',
      ].join(),
    );
    final batches = <int>[];
    var readable = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'sealHidden') {
            return _seal(call.arguments as String);
          }
          final lines = call.arguments as List;
          batches.add(lines.length);
          return [
            for (final line in lines) readable ? _open(line as String) : null,
          ];
        });
    expect(await store.all(), isEmpty);
    expect(batches, [50, 50, 50, 1]);

    readable = true;
    expect(await store.all(), hasLength(151));
    expect(batches, [50, 50, 50, 1, 50, 50, 50, 1]);

    // A new one is stored while they are being tried.
    readable = false;
    store = HiddenStore(file, cipher: _channel);
    final paused = Completer<void>();
    final started = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'sealHidden') {
            return _seal(call.arguments as String);
          }
          if (!started.isCompleted) started.complete();
          await paused.future;
          return [for (final _ in call.arguments as List) null];
        });
    final purge = store.purgeExpired();
    await started.future;
    await store.add(sms('scam that arrives now'));
    paused.complete();
    await purge;
    expect(await file.readAsLines(), hasLength(152));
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
