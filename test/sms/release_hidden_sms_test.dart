import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/existing_sms_cleanup.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/release_hidden_sms.dart';

void main() {
  late Directory dir;
  late HiddenStore hidden;
  late ReleasedMessages released;
  late _Phone phone;

  final scam = BlockedSms(
    sender: '+972500000050',
    body: 'שלמו http://bad.example',
    timestamp: DateTime(2026, 12, 13, 9, 30, 15, 250),
    verdict: 'malicious',
  );

  Future<void> release() => releaseHiddenSms(
    scam,
    hiddenStore: hidden,
    repository: phone,
    released: released,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_release');
    hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    released = ReleasedMessages(
      File('${dir.path}/${ReleasedMessages.fileName}'),
    );
    phone = _Phone();
    for (final day in [12, 14]) {
      await phone.saveIncoming(
        Message(
          id: 'day $day',
          address: scam.sender,
          body: 'day $day',
          timestamp: DateTime(2026, 12, day),
          isIncoming: true,
        ),
      );
    }
    await hidden.add(scam);
  });

  tearDown(() => dir.delete(recursive: true));

  Future<List<String>> conversation() async => [
    for (final m in await phone.messages(scam.sender)) m.body,
  ];

  test('goes back to its original time and place', () async {
    await release();
    expect(await conversation(), ['day 12', scam.body, 'day 14']);
    final message = (await phone.messages(scam.sender))[1];
    expect(message.timestamp, scam.timestamp);
    expect(message.isIncoming, isTrue);
    expect(await hidden.all(), isEmpty);
  });

  test('stays hidden when the phone does not save it', () async {
    phone.refuses = true;
    await expectLater(release(), throwsStateError);
    expect((await hidden.all()).single.body, scam.body);

    phone.refuses = false;
    await release();
    expect(await conversation(), ['day 12', scam.body, 'day 14']);
    expect(await hidden.all(), isEmpty);
  });

  test('is not saved twice when the first try stopped half-way', () async {
    await release();
    await hidden.add(scam);
    await release();
    expect(await conversation(), ['day 12', scam.body, 'day 14']);
    expect(await hidden.all(), isEmpty);
  });

  test('is not hidden again by the cleanup of the next launch', () async {
    await release();
    final other = Message(
      id: 'other',
      address: scam.sender,
      body: scam.body,
      timestamp: scam.timestamp.add(const Duration(days: 1)),
      isIncoming: true,
    );
    final inbox = [...await phone.messages(scam.sender), other];
    final deleted = <String>[];
    await cleanExistingSms(
      filter: const _BlocksLinks(),
      hiddenStore: hidden,
      released: released,
      readInbox: () async => inbox,
      delete: (id) async => deleted.add(id),
      canReadContacts: () async => true,
    );
    // Only this one message was released, not the sender or the text.
    expect(deleted, ['other']);
  });

  test('the released list holds neither text nor sender', () async {
    await release();
    final text = await released.file.readAsString();
    expect(text.trim(), matches(RegExp(r'^[0-9a-f]{64}$')));
  });
}

class _Phone extends FakeMessageRepository {
  bool refuses = false;

  @override
  Future<void> saveIncoming(Message message) async => refuses
      ? throw StateError('not the default SMS app')
      : super.saveIncoming(message);
}

class _BlocksLinks implements SmsFilter {
  const _BlocksLinks();

  @override
  Verdict decide(Sms sms) =>
      sms.body.contains('http') ? Verdict.malicious : Verdict.safe;
}
