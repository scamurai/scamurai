import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/protection_mode.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/cleanup_record.dart';
import 'package:safesms/sms/existing_sms_cleanup.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/release_hidden_sms.dart';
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

  Future<int> start({ContactLookup? lookupContact}) => checkUndecidedAgain(
    before: processStart,
    now: processStart,
    hiddenStore: hidden,
    readMessages: phone.messages,
    save: phone.saveIncoming,
    newHandler:
        ({required repository, required hiddenStore, required mayNotify}) =>
            IncomingSmsHandler(
              filter: _Filter(),
              repository: repository,
              hiddenStore: hiddenStore,
              lookupContact: lookupContact ?? (_) async => null,
              notify: (_, _, body) async {
                if (mayNotify()) notified.add(body);
              },
              readMode: () async => mode,
              readWhitelist: () async => throw StateError('no whitelist'),
            ),
  );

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

  test('a picture message with the same words and time is another '
      'message', () async {
    final text = sms('dinner at 7?');
    await hidden.add(
      BlockedSms(
        sender: text.sender,
        body: text.body,
        timestamp: text.timestamp,
        verdict: 'malicious',
        mms: 'id1',
        hasFiles: true,
      ),
      now: beforeStart,
      pdu: Uint8List.fromList([1, 2]),
    );
    await hidden.add(text, now: beforeStart);
    await start();
    expect((await inbox()).single.body, text.body);
    expect((await hidden.all()).single.mms, 'id1');
    expect(await hidden.readMms('id1'), [1, 2]);
  });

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

  test('keeps the record when the phone and the hidden store both refuse, and '
      'the next start delivers it', () async {
    hidden = _Store(hidden.file);
    await hidden.add(sms('dinner at 7?'), now: beforeStart);
    phone.refuses = true;
    (hidden as _Store).refuses = true;
    expect(await start(), 0);
    expect((await hidden.all()).single.verdict, 'timeout');
    expect(notified, isEmpty);

    phone.refuses = false;
    (hidden as _Store).refuses = false;
    expect(await start(), 1);
    expect(await inbox(), hasLength(1));
    expect(notified, hasLength(1));
    expect(await hidden.all(), isEmpty);
  });

  test('an expired message is deleted by the start, not delivered', () async {
    const day = Duration(days: 1);
    final cutoff = processStart.subtract(HiddenStore.retention);
    await hidden.add(sms('29 days'), now: cutoff.add(day));
    await hidden.add(sms('exactly 30 days'), now: cutoff);
    await hidden.add(sms('31 days'), now: cutoff.subtract(day));
    expect(await start(), 2);
    expect(await hidden.purgeExpired(now: processStart), 1);
    expect((await inbox()).map((m) => m.body), ['29 days', 'exactly 30 days']);
    expect(notified, ['29 days', 'exactly 30 days']);
    expect(await hidden.all(), isEmpty);
  });

  test('a saved message is not saved twice after a start that could not read '
      'the phone', () async {
    final safe = sms('dinner at 7?');
    await hidden.add(safe, now: beforeStart);
    await phone.saveIncoming(messageOf(safe));
    phone.unreadable = true;
    expect(await start(), 0);
    expect((await hidden.all()).single.verdict, 'timeout');

    phone.unreadable = false;
    expect(await start(), 1);
    expect(await inbox(), hasLength(1));
    expect(notified, isEmpty);
    expect(await hidden.all(), isEmpty);
  });

  test('a message only the phone refuses is kept as save_failed', () async {
    await hidden.add(sms('dinner at 7?'), now: beforeStart);
    phone.refuses = true;
    await start();
    expect((await hidden.all()).single.verdict, saveFailedVerdict);
    expect(notified, hasLength(1));
  });

  group('at the same moment as', () {
    late ReleasedMessages released;

    Future<void> release(BlockedSms sms) => releaseHiddenSms(
      sms,
      hiddenStore: hidden,
      save: phone.saveIncoming,
      released: released,
      readMessages: phone.messages,
      isMmsSaved: (_) async => false,
    );

    setUp(() {
      released = ReleasedMessages(
        File('${dir.path}/${ReleasedMessages.fileName}'),
      );
    });

    test('the cleanup, a saved message is not lost', () async {
      final scam = sms('scam');
      await hidden.add(scam, now: beforeStart);
      await phone.saveIncoming(messageOf(scam));
      final cleanupReads = Completer<void>();
      final replayIsDone = Completer<void>();
      final cleanup = cleanExistingSms(
        filter: _Filter(),
        hiddenStore: hidden,
        released: released,
        readInbox: () async {
          // It already knows the timeout record, which is removed now.
          cleanupReads.complete();
          await replayIsDone.future;
          return inbox();
        },
        delete: (id) async => phone.deleted.add(id),
        canReadContacts: () async => true,
        lookupContact: (_) async => null,
        record: CleanupRecord(
          File('${dir.path}/record'),
          changes: File('${dir.path}/changes'),
          rules: const [],
        ),
      );
      await cleanupReads.future;
      expect(await start(), 1);
      expect(await hidden.all(), isEmpty);
      replayIsDone.complete();
      expect(await cleanup, 1);
      expect(await inbox(), isEmpty);
      expect((await hidden.all()).single.verdict, 'malicious');
    });

    for (final body in ['scam', 'dinner at 7?']) {
      test('a release, "$body" is only in the inbox', () async {
        await hidden.add(sms(body), now: beforeStart);
        await start(
          lookupContact: (_) async {
            await release(sms(body));
            return null;
          },
        );
        expect(await inbox(), hasLength(1));
        expect(await hidden.all(), isEmpty);
        expect(notified, isEmpty);
      });
    }

    test('a release that still shows the old verdict, it leaves no copy '
        'behind', () async {
      final shown = sms('scam');
      await hidden.add(shown, now: beforeStart);
      await start();
      await release(shown);
      expect(await inbox(), hasLength(1));
      expect(await hidden.all(), isEmpty);
    });
  });
}

class _Filter implements SmsFilter {
  @override
  Verdict decide(Sms sms) =>
      sms.body.contains('scam') ? Verdict.malicious : Verdict.safe;
}

class _Store extends HiddenStore {
  _Store(super.file);

  bool refuses = false;

  @override
  Future<bool> decide(BlockedSms sms, String verdict) => refuses
      ? throw const FileSystemException('no space')
      : super.decide(sms, verdict);
}

class _Phone extends FakeMessageRepository {
  bool unreadable = false;
  bool refuses = false;

  /// The ids of the deleted messages.
  final deleted = <String>{};

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async => unreadable
      ? throw StateError('unreadable')
      : [
          for (final m in await super.messages(
            address,
            before: before,
            limit: limit,
          ))
            if (!deleted.contains(m.id)) m,
        ];

  @override
  Future<void> saveIncoming(Message message) async => refuses
      ? throw StateError('not the default SMS app')
      : super.saveIncoming(message);
}
