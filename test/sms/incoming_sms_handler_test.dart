import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/fake_sms_filter.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';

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
}
