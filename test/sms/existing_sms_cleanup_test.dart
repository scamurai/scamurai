import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/cleanup_record.dart';
import 'package:safesms/sms/existing_sms_cleanup.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/release_hidden_sms.dart';

void main() {
  late Directory dir;
  late HiddenStore hidden;
  late List<Message> phone;
  late int reads;

  CleanupRecord record({String rules = 'rules'}) => CleanupRecord(
    File('${dir.path}/${CleanupRecord.fileName}'),
    changes: File('${dir.path}/${CleanupRecord.changesFileName}'),
    rules: [rules, 'websites'],
  );

  Message msg(String id, String body, {String? name}) => Message(
    id: id,
    address: '+97250000000$id',
    body: body,
    timestamp: DateTime(2026, 12, 1, 9, int.parse(id)),
    isIncoming: true,
    contactName: name,
  );

  Future<bool> isDone() async => record().isDone(await record().state());

  /// What `DefaultSmsAppReceiver.kt` does.
  void changeDefaultApp() =>
      record().changes.writeAsBytesSync([1], mode: FileMode.append);

  Future<int> clean({
    Future<void> Function(String id)? delete,
    bool contacts = true,
    Future<String?> Function(String address)? lookupContact,
    Future<List<Message>> Function()? readInbox,
    String rules = 'rules',
  }) => cleanExistingSms(
    canReadContacts: () async => contacts,
    lookupContact: lookupContact ?? (_) async => null,
    filter: const _Filter(),
    hiddenStore: hidden,
    released: ReleasedMessages(File('${dir.path}/released')),
    readInbox:
        readInbox ??
        () async {
          reads++;
          return List.of(phone);
        },
    record: record(rules: rules),
    delete: delete ?? (id) async => phone.removeWhere((m) => m.id == id),
  );

  setUp(() async {
    reads = 0;
    dir = await Directory.systemTemp.createTemp('safesms_cleanup');
    hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    phone = [
      msg('1', 'See you at five'),
      msg('2', 'SCAM: pay now http://bad.example'),
      msg('3', 'SCAM: but from my daughter', name: 'Michal'),
      msg('4', 'SCAM: your parcel is waiting'),
    ];
  });

  tearDown(() => dir.delete(recursive: true));

  test('scams move to the hidden store; safe messages stay', () async {
    expect(await clean(), 2);
    expect(phone.map((m) => m.id), ['1', '3']);
    final blocked = await hidden.all();
    expect(blocked.map((b) => b.body), [
      'SCAM: pay now http://bad.example',
      'SCAM: your parcel is waiting',
    ]);
    expect(blocked.first.sender, '+972500000002');
    expect(blocked.first.timestamp, DateTime(2026, 12, 1, 9, 2));
    expect(blocked.first.verdict, 'malicious');
  });

  test('a scam SMS is hidden also when a hidden picture message has the same '
      'words, time and sender', () async {
    final scam = phone[1];
    await hidden.add(
      BlockedSms(
        sender: scam.address,
        body: scam.body,
        timestamp: scam.timestamp,
        verdict: 'malicious',
        mms: 'abc',
      ),
    );
    await clean();
    final same = (await hidden.all()).where((b) => b.body == scam.body);
    expect(same.map((b) => b.mms), ['abc', null]);
  });

  test('running twice neither duplicates nor loses messages', () async {
    await clean();
    await record().file.delete();
    expect(await clean(), 0);
    expect(reads, 2);
    expect(phone, hasLength(2));
    expect(await hidden.all(), hasLength(2));
  });

  test('a delete that failed is finished by the next run, '
      'without a second hidden copy', () async {
    expect(await clean(delete: (id) async => throw StateError('no')), 0);
    expect(phone, hasLength(4)); // Nothing lost.
    expect(await hidden.all(), hasLength(2));

    expect(await clean(), 2);
    expect(phone.map((m) => m.id), ['1', '3']);
    expect(await hidden.all(), hasLength(2));
  });

  test('without contacts permission nothing is touched', () async {
    // No permission: the phone reports no contact names at all.
    phone = [for (final m in phone) msg(m.id, m.body)];
    expect(await clean(contacts: false), 0);
    expect(phone, hasLength(4));
    expect(await hidden.all(), isEmpty);
  });

  test('nothing is touched when the contacts cannot be read, although the '
      'permission is on', () async {
    // The phone then reports no contact names either.
    phone = [for (final m in phone) msg(m.id, m.body)];
    final removed = await clean(
      lookupContact: (_) async => throw StateError('contacts are off'),
    );
    expect(removed, 0);
    expect(phone, hasLength(4));
    expect(await hidden.all(), isEmpty);

    // The next start, with the contacts back, finishes the job.
    final next = await clean(
      lookupContact: (address) async =>
          address == '+972500000003' ? 'Michal' : null,
    );
    expect(next, 2);
    expect(phone.map((m) => m.id), ['1', '3']);
  });

  test('it stops when the contacts become unreadable half-way', () async {
    phone = [for (final m in phone) msg(m.id, m.body)];
    var asked = 0;
    final removed = await clean(
      lookupContact: (_) async =>
          asked++ == 0 ? null : throw StateError('contacts are off'),
    );
    expect(removed, 1);
    expect(phone.map((m) => m.id), ['1', '3', '4']);
    expect(await hidden.all(), hasLength(1));
  });

  test('a message that could not be hidden is not deleted', () async {
    // A folder where the store file should be: every write fails.
    await Directory(hidden.file.path).create();
    expect(await clean(), 0);
    expect(phone, hasLength(4));
  });

  group('all messages are checked', () {
    test('once: the next start does not even read them', () async {
      expect(await clean(), 2);
      phone.add(msg('5', 'SCAM: not looked at'));
      expect(await clean(), 0);
      expect(reads, 1);
      expect(phone, hasLength(3));
    });

    test('again when the rules changed, and then not again', () async {
      await clean();
      phone.add(msg('5', 'SCAM: the new rules find it'));
      expect(await clean(rules: 'new rules'), 1);
      expect(await clean(rules: 'new rules'), 0);
      expect(reads, 2);
    });

    test('again when the record is gone or damaged', () async {
      await clean();
      await record().file.delete();
      await clean();
      await record().file.writeAsBytes([0xff, 0x00]);
      await clean();
      expect(reads, 3);
    });

    test('again after a run that could not finish', () async {
      // No contacts permission.
      await clean(contacts: false);
      expect(await isDone(), isFalse);
      // The contacts cannot be read.
      await clean(lookupContact: (_) async => throw StateError('off'));
      expect(await isDone(), isFalse);
      // A message could not be deleted.
      await clean(delete: (_) async => throw StateError('no'));
      expect(await isDone(), isFalse);
      // The phone's messages cannot be read.
      await expectLater(
        clean(readInbox: () async => throw StateError('no')),
        throwsStateError,
      );
      expect(await isDone(), isFalse);

      expect(await clean(), 2);
      expect(await isDone(), isTrue);
    });

    test('again when the default SMS app changed', () async {
      await clean();
      changeDefaultApp();
      phone.add(msg('5', 'SCAM: another app received it'));
      changeDefaultApp();
      expect(await clean(), 1);
      expect(await clean(), 0);
      expect(reads, 2);
    });

    test('again when the default SMS app changed during the check', () async {
      final removed = await clean(
        readInbox: () async {
          final snapshot = List.of(phone);
          changeDefaultApp();
          phone.add(msg('5', 'SCAM: another app received it'));
          changeDefaultApp();
          return snapshot;
        },
      );
      expect(removed, 2);
      expect(await isDone(), isFalse);
      expect(await clean(), 1);
      expect(phone.map((m) => m.id), ['1', '3']);
      expect(await isDone(), isTrue);
    });

    test('and an inbox that is really empty counts', () async {
      phone.clear();
      expect(await clean(), 0);
      expect(await isDone(), isTrue);
    });

    test('and a message released from the spam folder still stays', () async {
      await clean();
      final released = ReleasedMessages(File('${dir.path}/released'));
      final scam = (await hidden.all()).first;
      await released.add(scam);
      await hidden.remove(scam);
      phone.add(msg('2', scam.body));
      expect(await clean(rules: 'new rules'), 0);
      expect(phone.map((m) => m.id), contains('2'));
    });

    test('a record that cannot be saved does not fail the run', () async {
      await Directory(record().file.path).create();
      expect(await clean(), 2);
      expect(await clean(), 0);
      expect(reads, 2);
    });
  });
}

/// Like the real filter: a saved contact is always safe.
class _Filter implements SmsFilter {
  const _Filter();

  @override
  Verdict decide(Sms sms) => !sms.isContact && sms.body.contains('SCAM')
      ? Verdict.malicious
      : Verdict.safe;
}
