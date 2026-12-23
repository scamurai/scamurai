import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/checked_messages.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';

void main() {
  late Directory dir;
  late File file;
  late CheckedMessages store;
  final time = DateTime(2026, 12, 23, 10, 30);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_checked');
    file = File('${dir.path}/files/${CheckedMessages.fileName}');
    store = CheckedMessages(file);
  });
  tearDown(() => dir.delete(recursive: true));

  group('CheckedMessages', () {
    test('finds a message again by sender, time and text', () async {
      await store.add(sender: 'Clinic', body: 'שלום', timestamp: time);
      await store.add(sender: 'Other', body: 'hello', timestamp: time);
      final keys = await store.read();
      expect(keys, hasLength(2));
      String key(String sender, String body, DateTime at) =>
          CheckedMessages.keyOf(sender: sender, body: body, timestamp: at);
      expect(keys, contains(key('Clinic', 'שלום', time)));
      expect(keys, isNot(contains(key('Clinic', 'hello', time))));
      expect(keys, isNot(contains(key('Bank', 'שלום', time))));
      final later = time.add(const Duration(milliseconds: 1));
      expect(keys, isNot(contains(key('Clinic', 'שלום', later))));
    });

    test('is empty before the first message', () async {
      expect(await store.read(), isEmpty);
    });

    test('does not keep the text or the sender', () async {
      await store.add(
        sender: '0521234567',
        body: 'secret https://clinic.example/a',
        timestamp: time,
      );
      final saved = await file.readAsString();
      expect(saved, isNot(contains('secret')));
      expect(saved, isNot(contains('clinic')));
      expect(saved, isNot(contains('0521234567')));
    });

    test('a damaged line does not spoil the others', () async {
      await file.parent.create(recursive: true);
      await file.writeAsBytes([0xff, 0xfe, 0x61]);
      await store.add(sender: 'Clinic', body: 'a', timestamp: time);
      expect(await store.read(), hasLength(1));
    });
  });

  group('a message is remembered as checked', () {
    late FakeMessageRepository repository;

    Future<Verdict> handle(
      String body, {
      Verdict? server = Verdict.safe,
      String? contact,
      Future<bool> Function()? claim,
      CheckedMessages? into,
    }) {
      repository = FakeMessageRepository();
      return IncomingSmsHandler(
        filter: RulesSmsFilter.fromJson(
          File(RulesSmsFilter.rulesAsset).readAsStringSync(),
          File(RulesSmsFilter.blocklistAsset).readAsStringSync(),
        ),
        checkReputation: server == null
            ? null
            : (sms, local) async =>
                  sms.isContact || local != Verdict.safe ? local : server,
        readWhitelist: () async => Whitelist(
          const BundledWhitelist(domains: {'gov.il'}),
          const PersonalWhitelist(),
        ),
        markChecked: (into ?? store).add,
        repository: repository,
        hiddenStore: HiddenStore(File('${dir.path}/${HiddenStore.fileName}')),
        lookupContact: (_) async => contact,
        notify: (_, _, _) async {},
      ).handle(sender: '0521', body: body, timestamp: time, claim: claim);
    }

    test('when its website passed the lists and the server', () async {
      expect(await handle('https://news.example/a'), Verdict.safe);
      expect(await store.read(), {
        CheckedMessages.keyOf(
          sender: '0521',
          body: 'https://news.example/a',
          timestamp: time,
        ),
      });
    });

    test('also when it is delivered after the timeout', () async {
      await handle('https://news.example/a', claim: () async => false);
      expect(await store.read(), hasLength(1));
    });

    test('not without a link: there was nothing to check', () async {
      expect(await handle('שלום'), Verdict.safe);
      expect(await store.read(), isEmpty);
    });

    test('not with a short link or a shared platform', () async {
      for (final link in [
        'https://bit.ly/abc',
        'https://forms.gle/abc',
        'https://someone.github.io/a',
        'https://www.facebook.com/a',
        'https://news.example/a https://tiny.cc/b',
      ]) {
        await handle(link);
        expect(await store.read(), isEmpty, reason: link);
      }
    });

    test('not with a link the app cannot read', () async {
      await handle('https://news.example/a https://пример.рф/a');
      expect(await store.read(), isEmpty);
    });

    test('not when only the trusted list let it in', () async {
      final verdict = await handle(
        'https://www.gov.il/a',
        server: Verdict.suspicious,
      );
      expect(verdict, Verdict.safe);
      expect(await store.read(), isEmpty);
    });

    test('not when there is no server', () async {
      expect(
        await handle('https://news.example/a', server: null),
        Verdict.safe,
      );
      expect(await store.read(), isEmpty);
    });

    test('not from a contact, whose links are never checked', () async {
      await handle('https://news.example/a', contact: 'מיכל');
      expect(await store.read(), isEmpty);
    });

    test('not when it is hidden', () async {
      await handle('https://news.example/a', server: Verdict.malicious);
      expect(await store.read(), isEmpty);
    });

    test('and is delivered even if that fails', () async {
      // A folder where the file should be.
      final broken = CheckedMessages(File(dir.path));
      expect(
        await handle('https://news.example/a', into: broken),
        Verdict.safe,
      );
      final stored = await repository.messages('0521');
      expect(stored.single.body, 'https://news.example/a');
    });
  });
}
