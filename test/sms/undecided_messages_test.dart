import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/protection_mode.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/undecided_messages.dart';

void main() {
  late Directory dir;
  late HiddenStore hidden;
  late _Phone phone;
  late List<String> notified;
  ProtectionMode? mode;

  final processStart = DateTime(2026, 12, 24, 12);
  final beforeStart = processStart.subtract(const Duration(hours: 1));

  BlockedSms sms(String body, {String verdict = 'timeout'}) => BlockedSms(
    sender: '+972500000050',
    body: body,
    timestamp: DateTime(2026, 12, 24, 10, 30, 15, 250),
    verdict: verdict,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_undecided');
    hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    phone = _Phone();
    notified = [];
    mode = null;
  });

  tearDown(() => dir.delete(recursive: true));

  Future<int> start() async {
    final undecided = UndecidedMessages(before: processStart);
    await hidden.purgeExpired(now: processStart, onKept: undecided.collect);
    return undecided.checkAgain(
      hiddenStore: hidden,
      readMessages: phone.messages,
      handler: IncomingSmsHandler(
        filter: _Filter(),
        repository: phone,
        hiddenStore: hidden,
        lookupContact: (_) async => null,
        notify: (_, _, body) async => notified.add(body),
        readMode: () async => mode,
        readWhitelist: () async => throw StateError('no whitelist'),
      ),
    );
  }

  Future<List<Message>> inbox() => phone.messages('+972500000050');

  for (final verdict in ['timeout', 'error']) {
    test('a safe message hidden as $verdict goes to the inbox at its '
        'original time, with a notification', () async {
      final safe = sms('dinner at 7?', verdict: verdict);
      await hidden.add(safe, now: beforeStart);
      expect(await start(), 1);
      expect((await inbox()).single.body, safe.body);
      expect((await inbox()).single.timestamp, safe.timestamp);
      expect(notified, [safe.body]);
      expect(await hidden.all(), isEmpty);

      expect(await start(), 0);
      expect(await inbox(), hasLength(1));
    });
  }

  test('a scam stays hidden, once, with its real verdict', () async {
    await hidden.add(sms('scam'), now: beforeStart);
    await start();
    expect((await hidden.all()).single.verdict, 'malicious');
    expect(await inbox(), isEmpty);
    expect(notified, isEmpty);
  });

  test(
    'strict mode puts an unknown sender in the group without a PIN',
    () async {
      mode = ProtectionMode.strict;
      await hidden.add(sms('hello'), now: beforeStart);
      await start();
      expect(
        HiddenGroup.of((await hidden.all()).single.verdict),
        HiddenGroup.unknownSenders,
      );
      expect(notified, isEmpty);
    },
  );

  test('leaves decided messages and those of this process alone', () async {
    await hidden.add(
      sms('safe but blocked', verdict: 'suspicious'),
      now: beforeStart,
    );
    await hidden.add(sms('still waiting'), now: processStart);
    expect(await start(), 0);
    expect(await hidden.all(), hasLength(2));
    expect(notified, isEmpty);
  });

  test('a message that was saved before the app was closed is not saved or '
      'notified again', () async {
    final safe = sms('dinner at 7?');
    await hidden.add(safe, now: beforeStart);
    await phone.saveIncoming(
      Message(
        id: 'saved',
        address: safe.sender,
        body: safe.body,
        timestamp: safe.timestamp,
        isIncoming: true,
      ),
    );
    await start();
    expect(await inbox(), hasLength(1));
    expect(notified, isEmpty);
    expect(await hidden.all(), isEmpty);
  });

  test(
    'a scam that was hidden before the app was closed is kept once',
    () async {
      await hidden.add(sms('scam', verdict: 'malicious'), now: beforeStart);
      await hidden.add(sms('scam'), now: beforeStart);
      await start();
      expect((await hidden.all()).single.verdict, 'malicious');
    },
  );

  test('stays hidden when the phone cannot be read, and the next start tries '
      'again', () async {
    await hidden.add(sms('dinner at 7?'), now: beforeStart);
    phone.unreadable = true;
    expect(await start(), 0);
    expect((await hidden.all()).single.verdict, 'timeout');

    phone.unreadable = false;
    expect(await start(), 1);
    expect(await inbox(), hasLength(1));
  });
}

class _Filter implements SmsFilter {
  @override
  Verdict decide(Sms sms) =>
      sms.body.contains('scam') ? Verdict.malicious : Verdict.safe;
}

class _Phone extends FakeMessageRepository {
  bool unreadable = false;

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) => unreadable
      ? throw StateError('unreadable')
      : super.messages(address, before: before, limit: limit);
}
