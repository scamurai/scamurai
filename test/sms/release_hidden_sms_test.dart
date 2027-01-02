import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/cleanup_record.dart';
import 'package:safesms/sms/existing_sms_cleanup.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/mms_pdu.dart';
import 'package:safesms/sms/release_hidden_sms.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
    save: phone.saveIncoming,
    released: released,
    readMessages: phone.messages,
    isMmsSaved: (_) async => false,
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

  test('a picture message with the same words, time and sender is another '
      'message', () async {
    await phone.saveIncoming(
      Message(
        id: 'mms-123',
        address: scam.sender,
        body: scam.body,
        timestamp: scam.timestamp,
        isIncoming: true,
      ),
    );
    await release();
    expect(await conversation(), ['day 12', scam.body, scam.body, 'day 14']);
    expect(await hidden.all(), isEmpty);
    // The SMS itself is still not saved twice.
    await release();
    expect(await conversation(), hasLength(4));
  });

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

  test('is not saved twice when the inbox cannot be read on the second '
      'try', () async {
    const channel = MethodChannel('test/release');
    final rows = <Map<Object?, Object?>>[];
    Future<Object?> Function() read = () async => rows;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'messages') {
            return read();
          }
          final args = call.arguments as Map<Object?, Object?>;
          rows.add({...args, 'id': '${rows.length}', 'isIncoming': true});
          return rows.last;
        });
    final android = BackgroundMessageRepository(
      hiddenStore: hidden,
      released: released,
      channel: channel,
    );
    Future<void> releaseOnPhone() => android.release(scam);

    // An empty inbox is no failure, so this saves the message. Then the app
    // stopped before it left the hidden store.
    await releaseOnPhone();
    await hidden.add(scam);
    // What a null cursor in SmsStore.kt becomes, and a missing answer.
    for (final failure in <Future<Object?> Function()>[
      () async => throw PlatformException(code: 'IllegalStateException'),
      () async => null,
    ]) {
      read = failure;
      await expectLater(releaseOnPhone(), throwsA(isA<PlatformException>()));
      expect(rows, hasLength(1));
      expect(await hidden.all(), hasLength(1));
    }

    read = () async => rows;
    await releaseOnPhone();
    expect(rows, hasLength(1));
    expect(await hidden.all(), isEmpty);
  });

  test('a new picture message with the words of a released SMS is '
      'saved', () async {
    const channel = MethodChannel('test/release_mms');
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          final args = call.arguments as Map<Object?, Object?>;
          return call.method == 'messages'
              ? [
                  {
                    'id': '1',
                    'address': scam.sender,
                    'body': scam.body,
                    'timestamp': scam.timestamp.millisecondsSinceEpoch,
                    'isIncoming': true,
                  },
                ]
              : {...args, 'id': 'mms-1', 'body': '', 'isIncoming': true};
        });
    final android = BackgroundMessageRepository(
      hiddenStore: hidden,
      released: released,
      channel: channel,
    );
    await android.release(scam);
    expect(calls, isNot(contains('insertIncoming')));
    await android.saveIncoming(
      Message(
        id: 'incoming',
        address: scam.sender,
        body: scam.body,
        timestamp: scam.timestamp,
        isIncoming: true,
        mms: IncomingMms(
          id: 'abc',
          content: const MmsContent(),
          pdu: Uint8List(0),
        ),
      ),
    );
    expect(calls.last, 'insertIncomingMms');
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
      lookupContact: (_) async => null,
      record: CleanupRecord(
        File('${dir.path}/${CleanupRecord.fileName}'),
        changes: File('${dir.path}/changes'),
        rules: const [],
      ),
    );
    // Only this one message was released, not the sender or the text.
    expect(deleted, ['other']);
  });

  group('while the cleanup of the launch is running', () {
    Future<int> clean({Future<void> Function()? beforeDelete}) =>
        cleanExistingSms(
          filter: const _BlocksLinks(),
          hiddenStore: hidden,
          released: released,
          readInbox: () => phone.messages(scam.sender),
          delete: (id) async {
            await beforeDelete?.call();
            phone.deleted.add(id);
          },
          canReadContacts: () async => true,
          lookupContact: (_) async => null,
          record: CleanupRecord(
            File('${dir.path}/${CleanupRecord.fileName}'),
            changes: File('${dir.path}/changes'),
            rules: const [],
          ),
        );

    Future<void> expectOnlyInInbox() async {
      final inbox = await phone.messages(scam.sender);
      expect(inbox.where((m) => m.body == scam.body), hasLength(1));
      expect(await hidden.all(), isEmpty);
    }

    test('a release during the deletion waits, then saves it once', () async {
      // In the inbox and not hidden yet.
      await hidden.remove(scam);
      await phone.saveIncoming(_message(scam));
      final deleting = Completer<void>();
      final resume = Completer<void>();
      final cleanup = clean(
        beforeDelete: () {
          deleting.complete();
          return resume.future;
        },
      );
      await deleting.future;
      expect((await hidden.all()).single.body, scam.body);

      final releasing = release();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      resume.complete();
      await Future.wait([cleanup, releasing]);
      await expectOnlyInInbox();
    });

    test('a release after its inbox read is respected', () async {
      // Hidden and still in the inbox: the last deletion failed.
      await phone.saveIncoming(_message(scam));
      final older = BlockedSms(
        sender: scam.sender,
        body: 'http://older.example',
        timestamp: DateTime(2026, 12, 11),
        verdict: 'malicious',
      );
      await phone.saveIncoming(_message(older, id: 'older'));
      Future<void>? releasing;
      final removed = await clean(
        beforeDelete: () {
          // The cleanup is still busy with the older message.
          releasing ??= release();
          return Future<void>.delayed(const Duration(milliseconds: 50));
        },
      );
      await releasing;
      expect(removed, 1);
      expect(phone.deleted, {'older'});
      await hidden.remove(older);
      await expectOnlyInInbox();
    });
  });

  group('a safe answer that comes after the timeout', () {
    const channel = MethodChannel('test/late');
    final lateSms = BlockedSms(
      sender: '+972500000051',
      body: 'late but safe',
      timestamp: DateTime(2026, 12, 13, 9),
      verdict: 'timeout',
    );
    late List<Map<Object?, Object?>> rows;
    late int refusals;
    late Future<void> Function() beforeInsert;
    late BackgroundMessageRepository repository;
    late int notifications;

    setUp(() async {
      rows = [];
      refusals = 0;
      beforeInsert = () async {};
      notifications = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'messages') return [...rows];
            await beforeInsert();
            if (refusals > 0) {
              refusals--;
              throw PlatformException(code: 'refused');
            }
            final args = call.arguments as Map<Object?, Object?>;
            rows.add({...args, 'id': '${rows.length}', 'isIncoming': true});
            return rows.last;
          });
      repository = BackgroundMessageRepository(
        hiddenStore: hidden,
        released: released,
        channel: channel,
      );
      await hidden.remove(scam);
      await hidden.add(lateSms);
    });

    Future<void> deliverLate() =>
        IncomingSmsHandler(
          filter: const _BlocksLinks(),
          repository: repository,
          hiddenStore: hidden,
          lookupContact: (_) async => null,
          notify: (_, _, _) async => notifications++,
        ).handle(
          sender: lateSms.sender,
          body: lateSms.body,
          timestamp: lateSms.timestamp,
          claim: () async => false,
        );

    Future<void> expectOnce() async {
      expect(rows, hasLength(1));
      expect(await hidden.all(), isEmpty);
    }

    test('delivers the message when nobody released it', () async {
      await deliverLate();
      await expectOnce();
      expect(notifications, 1);
    });

    test('does not save it again after a release', () async {
      await repository.release(lateSms);
      await deliverLate();
      await expectOnce();
    });

    test('is respected by a release that comes second', () async {
      await deliverLate();
      await repository.release(lateSms);
      await expectOnce();
    });

    for (final releaseFirst in [true, false]) {
      test('waits for a release at the same moment, or the other way round '
          '(release first: $releaseFirst)', () async {
        final inserting = Completer<void>();
        final resume = Completer<void>();
        beforeInsert = () {
          if (!inserting.isCompleted) inserting.complete();
          return resume.future;
        };
        final first = releaseFirst
            ? repository.release(lateSms)
            : deliverLate();
        await inserting.future;
        final second = releaseFirst
            ? deliverLate()
            : repository.release(lateSms);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        resume.complete();
        await Future.wait([first, second]);
        await expectOnce();
      });
    }

    test('still delivers it when the release failed', () async {
      refusals = 1;
      await expectLater(
        repository.release(lateSms),
        throwsA(isA<PlatformException>()),
      );
      await deliverLate();
      await expectOnce();
    });
  });

  test('the released list holds neither text nor sender', () async {
    await release();
    final text = await released.file.readAsString();
    for (final line in text.trim().split('\n')) {
      expect(line, matches(RegExp(r'^(not-scam:)?[0-9a-f]{64}$')));
    }
  });

  group('the links of a released message', () {
    BlockedSms hidden(String verdict) => BlockedSms(
      sender: '0500000001',
      body: 'see https://news.example/$verdict',
      timestamp: DateTime(2026, 12, 1, 9),
      verdict: verdict,
    );
    String keyOf(BlockedSms sms) =>
        ReleasedMessages.keyOf(sms.sender, sms.timestamp, sms.body);

    for (final verdict in ['malicious', 'suspicious', 'timeout', 'error']) {
      test('stay closed after "$verdict"', () async {
        await released.add(hidden(verdict));
        expect(await released.readScams(), {keyOf(hidden(verdict))});
      });
    }

    for (final verdict in ['unknown_sender', 'save_failed']) {
      test('can open after "$verdict"', () async {
        await released.add(hidden(verdict));
        expect(await released.readScams(), isEmpty);
        expect(await released.read(), contains(keyOf(hidden(verdict))));
      });
    }

    test('stay closed when an older version released it', () async {
      final key = keyOf(hidden('unknown_sender'));
      await released.file.writeAsString('\n$key\n');
      expect(await released.readScams(), {key});
    });
  });
}

Message _message(BlockedSms sms, {String id = 'stored'}) => Message(
  id: id,
  address: sms.sender,
  body: sms.body,
  timestamp: sms.timestamp,
  isIncoming: true,
);

class _Phone extends FakeMessageRepository {
  bool refuses = false;

  /// The ids of the deleted messages.
  final deleted = <String>{};

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async => [
    for (final m in await super.messages(address, before: before, limit: limit))
      if (!deleted.contains(m.id)) m,
  ];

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
