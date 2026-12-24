import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/fake_sms_filter.dart';
import 'package:safesms/filter/reputation_filter.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';
import 'package:safesms/sms/message_repository.dart';

void main() {
  late Directory dir;
  late FakeMessageRepository repo;
  late HiddenStore hidden;
  late List<String> notifications;
  late List<String> notifiedAddresses;
  late IncomingSmsHandler handler;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_test');
    repo = FakeMessageRepository();
    hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    notifications = [];
    notifiedAddresses = [];
    handler = IncomingSmsHandler(
      filter: const FakeSmsFilter(),
      repository: repo,
      hiddenStore: hidden,
      lookupContact: (address) async =>
          address == '+972500000001' ? 'מיכל' : null,
      notify: (address, title, body) async {
        notifications.add('$title: $body');
        notifiedAddresses.add(address);
      },
    );
  });

  tearDown(() => dir.delete(recursive: true));

  Future<int> storedCount() async {
    var count = 0;
    for (final c in await repo.conversations()) {
      count += (await repo.messages(c.address)).length;
    }
    return count;
  }

  test('a safe SMS is stored, labelled and notified', () async {
    final before = await storedCount();
    final verdict = await handler.handle(
      sender: '+972500000001',
      body: 'אני בדרך',
      timestamp: DateTime(2026, 11, 27, 12),
    );
    expect(verdict, Verdict.safe);
    expect(await storedCount(), before + 1);
    // Find it by text: the sample data's times depend on when the test runs.
    final messages = await repo.messages('+972500000001');
    final stored = messages.singleWhere((m) => m.body == 'אני בדרך');
    expect(stored.body, 'אני בדרך');
    expect(stored.contactName, 'מיכל');
    expect(notifications, ['מיכל: אני בדרך']);
    expect(notifiedAddresses, ['+972500000001']);
    expect(await hidden.all(), isEmpty);
  });

  test('a scam is not stored, not notified, only hidden', () async {
    final before = await storedCount();
    final stream = <Object>[];
    final sub = repo.newMessages.listen(stream.add);

    final verdict = await handler.handle(
      sender: 'IsraelPost',
      body: 'SCAM: pay 3.90 now http://bad.example',
      timestamp: DateTime(2026, 11, 27, 12),
    );
    await sub.cancel();

    expect(verdict, Verdict.malicious);
    expect(await storedCount(), before);
    expect(stream, isEmpty);
    expect(notifications, isEmpty);
    final blocked = await hidden.all();
    expect(blocked.single.sender, 'IsraelPost');
    expect(blocked.single.verdict, 'malicious');
  });

  test(
    'an unknown link is stored once and never shown when the server is off',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final endpoint = 'http://127.0.0.1:${server.port}';
      await server.close();
      final reputation = ReputationFilter.fromEndpoint(
        endpoint,
        allowLoopbackHttp: true,
      )!;
      handler = IncomingSmsHandler(
        filter: const FakeSmsFilter(),
        checkReputation: reputation.check,
        repository: repo,
        hiddenStore: hidden,
        lookupContact: (_) async => null,
        notify: (address, title, body) async => notifications.add(body),
      );
      final before = await storedCount();
      expect(
        await handler.handle(
          sender: '+972500000077',
          body: 'Read example.com/article',
          timestamp: DateTime.utc(2026, 12, 15),
        ),
        Verdict.suspicious,
      );
      expect(await storedCount(), before);
      expect(notifications, isEmpty);
      expect((await hidden.all()).single.verdict, 'suspicious');
    },
  );

  test('a scam the timeout already hid is left alone', () async {
    final before = await storedCount();
    await handler.handle(
      sender: 'IsraelPost',
      body: 'SCAM: pay now http://bad.example',
      timestamp: DateTime(2026, 11, 27, 12),
      claim: () async => false,
    );
    expect(await storedCount(), before);
    expect(notifications, isEmpty);
    expect(await hidden.all(), isEmpty);
  });

  test('a safe message the timeout hid is delivered late, '
      'and leaves the hidden store', () async {
    final time = DateTime(2026, 11, 27, 12);
    BlockedSms timedOut(String body) => BlockedSms(
      sender: '+972500000001',
      body: body,
      timestamp: time,
      verdict: 'timeout',
    );
    // What the native side wrote when its timeout fired.
    await hidden.add(timedOut('another one'));
    await hidden.add(timedOut('אני בדרך'));
    final before = await storedCount();

    final verdict = await handler.handle(
      sender: '+972500000001',
      body: 'אני בדרך',
      timestamp: time,
      claim: () async => false,
    );

    expect(verdict, Verdict.safe);
    expect(await storedCount(), before + 1);
    expect(notifications, ['מיכל: אני בדרך']);
    expect((await hidden.all()).single.body, 'another one');
  });

  test('a claimed message is handled as usual', () async {
    var asked = 0;
    await handler.handle(
      sender: 'IsraelPost',
      body: 'SCAM: pay now http://bad.example',
      timestamp: DateTime(2026, 11, 27, 12),
      claim: () async {
        asked++;
        return true;
      },
    );
    expect(asked, 1);
    expect((await hidden.all()).single.verdict, 'malicious');
  });

  test('a failing contact lookup counts as unknown, not a crash', () async {
    handler = IncomingSmsHandler(
      filter: const FakeSmsFilter(),
      repository: repo,
      hiddenStore: hidden,
      lookupContact: (_) async => throw Exception('no permission'),
      notify: (address, title, body) async => notifications.add(title),
    );
    final verdict = await handler.handle(
      sender: '+972500000077',
      body: 'שלום',
      timestamp: DateTime(2026, 11, 27),
    );
    expect(verdict, Verdict.safe);
    expect(notifications, ['+972500000077']);
  });

  test('hidden store reads back the native fallback format', () async {
    await File(hidden.file.path).writeAsString(
      '{"sender":"X","body":"b","timestamp":1,"verdict":"timeout"}\n',
    );
    final blocked = await hidden.all();
    expect(blocked.single.verdict, 'timeout');
  });

  IncomingSmsHandler realHandler({String? contact}) => IncomingSmsHandler(
    filter: RulesSmsFilter.fromJson(
      File(RulesSmsFilter.rulesAsset).readAsStringSync(),
      File(RulesSmsFilter.blocklistAsset).readAsStringSync(),
    ),
    repository: repo,
    hiddenStore: hidden,
    lookupContact: (_) async => contact,
    notify: (address, title, body) async => notifications.add('$title: $body'),
  );

  test(
    'real filter hides malicious and suspicious SMS once without delivery',
    () async {
      final before = await storedCount();
      final real = realHandler();
      expect(
        await real.handle(
          sender: 'Unknown',
          body: 'https://il-post-delivery.example/pay',
          timestamp: DateTime(2026, 11, 27),
        ),
        Verdict.malicious,
      );
      expect(
        await real.handle(
          sender: 'Unknown',
          body:
              'Immediate action: verify your details https://unlisted.example',
          timestamp: DateTime(2026, 11, 27),
        ),
        Verdict.suspicious,
      );
      expect(await storedCount(), before);
      expect(notifications, isEmpty);
      expect((await hidden.all()).map((record) => record.verdict), [
        'malicious',
        'suspicious',
      ]);
    },
  );

  test('real filter delivers matching text from a saved contact', () async {
    final before = await storedCount();
    final body = 'https://il-post-delivery.example/pay';
    expect(
      await realHandler(contact: 'מיכל').handle(
        sender: '+972500000001',
        body: body,
        timestamp: DateTime(2026, 11, 27),
      ),
      Verdict.safe,
    );
    expect(await storedCount(), before + 1);
    expect(notifications, ['מיכל: $body']);
    expect(await hidden.all(), isEmpty);
  });

  test('a safe SMS whose first save fails is saved on retry', () async {
    final flaky = _FailingSaves(failures: 1);
    handler = IncomingSmsHandler(
      filter: const FakeSmsFilter(),
      repository: flaky,
      hiddenStore: hidden,
      lookupContact: (_) async => null,
      notify: (address, title, body) async => notifications.add(body),
    );
    final verdict = await handler.handle(
      sender: '+972500000088',
      body: 'נסיון שני',
      timestamp: DateTime(2026, 11, 27),
    );
    expect(verdict, Verdict.safe);
    expect(flaky.attempts, 2);
    expect((await flaky.messages('+972500000088')).single.body, 'נסיון שני');
    expect(notifications, ['נסיון שני']);
    expect(await hidden.all(), isEmpty);
  });

  test('a safe SMS the store keeps refusing is notified and kept, '
      'not reported as an error', () async {
    handler = IncomingSmsHandler(
      filter: const FakeSmsFilter(),
      repository: _FailingSaves(failures: 99),
      hiddenStore: hidden,
      lookupContact: (_) async => null,
      notify: (address, title, body) async => notifications.add(body),
    );
    final verdict = await handler.handle(
      sender: '+972500000089',
      body: 'חשוב',
      timestamp: DateTime(2026, 11, 27),
    );
    expect(verdict, Verdict.safe);
    expect(notifications, ['חשוב']);
    final kept = await hidden.all();
    expect(kept.single.verdict, saveFailedVerdict);
    expect(kept.single.body, 'חשוב');
  });

  for (final lateDelivery in [false, true]) {
    test('when both saves and the backup fail, '
        '${lateDelivery ? "keep the timeout" : "signal the native fallback"} '
        'without notifying', () async {
      final sms = BlockedSms(
        sender: '+972500000091',
        body: 'See you soon',
        timestamp: DateTime(2026, 11, 27),
        verdict: 'timeout',
      );
      if (lateDelivery) await hidden.add(sms);
      final phone = _FailingSaves(failures: 2);
      final failing = IncomingSmsHandler(
        filter: const FakeSmsFilter(),
        repository: phone,
        hiddenStore: _RefusedBackup(hidden.file),
        lookupContact: (_) async => null,
        notify: (_, _, body) async => notifications.add(body),
      );

      await expectLater(
        failing.handle(
          sender: sms.sender,
          body: sms.body,
          timestamp: sms.timestamp,
          claim: () async => !lateDelivery,
        ),
        throwsA(isA<FileSystemException>()),
      );

      expect(phone.attempts, 2);
      expect(await phone.messages(sms.sender), isEmpty);
      expect(notifications, isEmpty);
      final records = await hidden.all();
      if (lateDelivery) {
        expect(records.single.toJson(), sms.toJson());
      } else {
        expect(records, isEmpty);
      }
    });
  }

  test('a failing notification does not hide a stored safe SMS', () async {
    handler = IncomingSmsHandler(
      filter: const FakeSmsFilter(),
      repository: repo,
      hiddenStore: hidden,
      lookupContact: (_) async => null,
      notify: (address, title, body) async => throw Exception('no permission'),
    );
    final verdict = await handler.handle(
      sender: '+972500000090',
      body: 'בלי התראה',
      timestamp: DateTime(2026, 11, 27),
    );
    expect(verdict, Verdict.safe);
    expect((await repo.messages('+972500000090')).single.body, 'בלי התראה');
    expect(await hidden.all(), isEmpty);
  });
}

/// Reads and removes real timeout records, but cannot save a backup.
class _RefusedBackup extends HiddenStore {
  _RefusedBackup(super.file);

  @override
  Future<void> add(BlockedSms sms, {DateTime? now, Uint8List? pdu}) async {
    throw const FileSystemException('backup refused');
  }
}

/// Fails the first [failures] saves, then stores like the fake repository.
class _FailingSaves extends FakeMessageRepository {
  _FailingSaves({required this.failures});

  final int failures;
  int attempts = 0;

  @override
  Future<void> saveIncoming(Message message) async {
    attempts++;
    if (attempts <= failures) throw Exception('store refused');
    await super.saveIncoming(message);
  }
}
