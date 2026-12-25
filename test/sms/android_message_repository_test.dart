import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/android_message_repository.dart';
import 'package:safesms/sms/cleanup_record.dart';
import 'package:safesms/sms/existing_sms_cleanup.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/mms_pdu.dart';
import 'package:safesms/sms/release_hidden_sms.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AndroidMessageRepository.channelName);

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final calls = <MethodCall>[];

  Map<String, Object?> row(String id, {bool incoming = true}) => {
    'id': id,
    'address': '+972500000001',
    'body': 'שלום $id',
    'timestamp': 1764230400000,
    'isIncoming': incoming,
    'contactName': 'מיכל',
  };

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final args = call.arguments as Map<Object?, Object?>?;
      switch (call.method) {
        case 'conversations':
          return [row('1')];
        case 'messages':
          return [row('1'), row('2', incoming: false)];
        case 'resend':
          return {...row(args!['id']! as String, incoming: false)};
        case 'send':
          return {...row('3', incoming: false), 'body': args!['body']};
        case 'insertIncoming':
          return {...row('4'), 'body': args!['body']};
      }
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('an MMS is stored with its parts and read back', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'insertIncomingMms' => {
          ...row('mms-7'),
          'pictures': ['12'],
          'hasOtherFile': true,
        },
        'picture' => Uint8List.fromList([1, 2]),
        _ => null,
      };
    });
    final repository = AndroidMessageRepository();
    final stored = repository.newMessages.first;
    await repository.saveIncoming(
      Message(
        id: 'incoming',
        address: '+972500000001',
        body: 'שלום',
        timestamp: DateTime.fromMillisecondsSinceEpoch(1764230400000),
        isIncoming: true,
        mms: IncomingMms(
          id: 'abc',
          pdu: Uint8List(0),
          content: MmsContent(
            subject: 'נושא',
            parts: [
              MmsPart(type: 'text/plain', data: utf8.encode('שלום')),
              MmsPart(type: 'image/jpeg', data: Uint8List.fromList([1, 2])),
            ],
          ),
        ),
      ),
    );
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['id'], 'abc');
    expect(args['subject'], 'נושא');
    final [text as Map, picture as Map] = args['parts']! as List;
    expect(text['text'], 'שלום');
    expect(text.containsKey('data'), isFalse);
    expect(picture['type'], 'image/jpeg');
    expect(picture['data'], [1, 2]);

    final message = await stored;
    expect(message.pictures, ['12']);
    expect(message.hasOtherFile, isTrue);
    expect(await repository.picture('12'), [1, 2]);
  });

  test('a contact lookup that fails is not the same as no contact', () async {
    final repository = AndroidMessageRepository();
    expect(await repository.lookupContact('+972500000001'), isNull);

    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'IllegalStateException');
    });
    await expectLater(
      repository.lookupContact('+972500000001'),
      throwsA(isA<PlatformException>()),
    );
    // The screens only show a name, so they show the number instead.
    expect(await repository.contactName('+972500000001'), isNull);
  });

  test('reads conversations into Messages', () async {
    final list = await AndroidMessageRepository().conversations();
    expect(list, hasLength(1));
    expect(list.single.id, '1');
    expect(list.single.contactName, 'מיכל');
    expect(list.single.isIncoming, isTrue);
    expect(
      list.single.timestamp,
      DateTime.fromMillisecondsSinceEpoch(1764230400000),
    );
  });

  test('reads one conversation by address', () async {
    final list = await AndroidMessageRepository().messages('+972500000001');
    expect(list.map((m) => m.isIncoming), [true, false]);
    expect(calls.single.arguments, {
      'address': '+972500000001',
      'before': null,
      'limit': 100,
    });
  });

  test('send stores and announces the sent message', () async {
    final repo = AndroidMessageRepository();
    final next = repo.newMessages.first;
    await repo.send('+972500000001', 'מה נשמע?');
    final sent = await next;
    expect(sent.body, 'מה נשמע?');
    expect(sent.isIncoming, isFalse);
  });

  test('saveIncoming stores and announces the message', () async {
    final repo = AndroidMessageRepository();
    final next = repo.newMessages.first;
    await repo.saveIncoming(
      Message(
        id: 'tmp',
        address: '+972500000001',
        body: 'הגעתי',
        timestamp: DateTime(2026, 11, 27),
        isIncoming: true,
      ),
    );
    expect((await next).id, '4');
    expect(calls.single.method, 'insertIncoming');
  });

  test('reading all messages for the cleanup fails loudly: unread messages '
      'must not count as checked', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'IllegalStateException');
    });
    await expectLater(
      AndroidMessageRepository().inbox(),
      throwsA(isA<PlatformException>()),
    );
  });

  test('a message that Android did not delete is an error', () async {
    Object? answer = true;
    messenger.setMockMethodCallHandler(channel, (_) async => answer);
    final repository = AndroidMessageRepository();
    await repository.delete('1');
    answer = false;
    await expectLater(repository.delete('1'), throwsStateError);
    answer = null;
    await expectLater(repository.delete('1'), throwsStateError);
  });

  group('the cleanup of the next start finishes the job after Android '
      'silently refused', () {
    late Directory dir;
    late HiddenStore hidden;
    late bool canRead;
    late bool canDelete;
    late bool canReadContacts;
    late bool isContact;
    late int reads;
    late List<Map<String, Object?>> stored;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('safesms_refused');
      hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
      canRead = canDelete = canReadContacts = true;
      isContact = false;
      reads = 0;
      stored = [row('1'), row('2')];
      // Answers like SmsStore.kt.
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'inbox') {
          if (!canRead) throw PlatformException(code: 'IllegalStateException');
          reads++;
          final name = isContact && canReadContacts ? 'מיכל' : null;
          return [
            for (final r in stored) {...r, 'contactName': name},
          ];
        }
        if (call.method == 'lookupContact') {
          if (!canReadContacts) {
            throw PlatformException(code: 'IllegalStateException');
          }
          return isContact ? 'מיכל' : null;
        }
        if (call.method == 'delete') {
          if (!canDelete) return false;
          final id = (call.arguments as Map<Object?, Object?>)['id'];
          stored = [...stored.where((r) => r['id'] != id)];
          return true;
        }
        return null;
      });
    });

    tearDown(() => dir.delete(recursive: true));

    Future<int> clean({bool permission = true}) {
      final repository = AndroidMessageRepository();
      return cleanExistingSms(
        filter: const _HidesTwo(),
        hiddenStore: hidden,
        released: ReleasedMessages(File('${dir.path}/released')),
        readInbox: repository.inbox,
        delete: repository.delete,
        canReadContacts: () async => permission,
        lookupContact: repository.lookupContact,
        record: CleanupRecord(
          File('${dir.path}/${CleanupRecord.fileName}'),
          changes: File('${dir.path}/${CleanupRecord.changesFileName}'),
          rules: const [],
        ),
      );
    }

    test('to delete', () async {
      canDelete = false;
      expect(await clean(), 0);
      expect(stored, hasLength(2));
      canDelete = true;
      expect(await clean(), 1);
      expect(stored.single['id'], '1');
      expect(await hidden.all(), hasLength(1));
    });

    for (final permission in [true, false]) {
      test('to read the contacts (seen only by the lookup: $permission): '
          'the message of a saved contact stays', () async {
        isContact = true;
        canReadContacts = false;
        expect(await clean(permission: permission), 0);
        expect(stored, hasLength(2));
        expect(await hidden.all(), isEmpty);
        final before = reads;

        canReadContacts = true;
        expect(await clean(), 0);
        expect(await clean(), 0);
        expect(reads, before + 1);
        expect(stored, hasLength(2));
        expect(await hidden.all(), isEmpty);
      });
    }

    test('nothing: a phone without contacts is still cleaned once', () async {
      expect(await clean(), 1);
      expect(await clean(), 0);
      expect(reads, 1);
    });

    test('to read', () async {
      canRead = false;
      await expectLater(clean(), throwsA(isA<PlatformException>()));
      canRead = true;
      expect(await clean(), 1);
      expect(stored.single['id'], '1');
      expect(await hidden.all(), hasLength(1));
    });
  });

  test('a missing permission gives an empty list, not a crash', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'SecurityException');
    });
    expect(await AndroidMessageRepository().conversations(), isEmpty);
  });

  test('a send that fails later is announced as failed, same id', () async {
    final repo = AndroidMessageRepository();
    final next = repo.newMessages.first;
    // What SmsSentReceiver.kt does through SmsChannel.announceChanged.
    await messenger.handlePlatformMessage(
      AndroidMessageRepository.channelName,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('onMessageChanged', {
          ...row('3', incoming: false),
          'failed': true,
        }),
      ),
      (_) {},
    );
    final changed = await next;
    expect(changed.id, '3');
    expect(changed.failed, isTrue);
  });

  test('rows without the failed key read as not failed', () async {
    final list = await AndroidMessageRepository().conversations();
    expect(list.single.failed, isFalse);
  });

  test('resend sends the same message again and announces it', () async {
    final repo = AndroidMessageRepository();
    final next = repo.newMessages.first;
    await repo.resend(
      Message(
        id: '3',
        address: '+972500000001',
        body: 'שלום 3',
        timestamp: DateTime(2026, 11, 27),
        isIncoming: false,
        failed: true,
      ),
    );
    expect(calls.single.method, 'resend');
    expect(calls.single.arguments, {'id': '3'});
    final again = await next;
    expect(again.id, '3');
    expect(again.failed, isFalse);
  });

  test('older pages ask for messages before a time', () async {
    final before = DateTime.fromMillisecondsSinceEpoch(1764230400000);
    await AndroidMessageRepository().messages(
      '+972500000001',
      before: before,
      limit: 50,
    );
    expect(calls.single.arguments, {
      'address': '+972500000001',
      'before': 1764230400000,
      'limit': 50,
    });
  });
}

class _HidesTwo implements SmsFilter {
  const _HidesTwo();

  @override
  Verdict decide(Sms sms) =>
      sms.body.endsWith('2') ? Verdict.malicious : Verdict.safe;
}
