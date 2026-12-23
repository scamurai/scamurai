import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/existing_sms_cleanup.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/release_hidden_sms.dart';

void main() {
  late Directory dir;
  late HiddenStore hidden;
  late List<Message> phone;

  Message msg(String id, String body, {String? name}) => Message(
    id: id,
    address: '+97250000000$id',
    body: body,
    timestamp: DateTime(2026, 12, 1, 9, int.parse(id)),
    isIncoming: true,
    contactName: name,
  );

  Future<int> clean({
    Future<void> Function(String id)? delete,
    bool contacts = true,
    Future<String?> Function(String address)? lookupContact,
  }) => cleanExistingSms(
    canReadContacts: () async => contacts,
    lookupContact: lookupContact ?? (_) async => null,
    filter: const _Filter(),
    hiddenStore: hidden,
    released: ReleasedMessages(File('${dir.path}/released')),
    readInbox: () async => List.of(phone),
    delete: delete ?? (id) async => phone.removeWhere((m) => m.id == id),
  );

  setUp(() async {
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
    expect(await clean(), 0);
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
}

/// Like the real filter: a saved contact is always safe.
class _Filter implements SmsFilter {
  const _Filter();

  @override
  Verdict decide(Sms sms) => !sms.isContact && sms.body.contains('SCAM')
      ? Verdict.malicious
      : Verdict.safe;
}
