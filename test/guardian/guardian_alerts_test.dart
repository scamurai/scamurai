// The guardian hears that a scam was blocked, and nothing about the message
// (issue #231).
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/filter/protection_mode.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/guardian/guardian.dart';
import 'package:safesms/guardian/guardian_alerts.dart';
import 'package:safesms/sms/blocked_senders.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';
import 'package:safesms/ui/strings.dart';

import '../phone_messages.dart';

const _dana = Contact(name: 'Dana', number: '+972500000201');
const _gil = Contact(name: 'Gil', number: '+972500000202');
const _sender = '+972521234567';
const _parcel =
    'החבילה שלך מעוכבת במכס, יש לשלם דמי משלוח https://parcel-help.example/a7';

void main() {
  late Directory dir;
  late GuardianStore store;
  late GuardianAlerts alerts;
  late PhoneMessages messages;
  late DateTime now;

  final rules = RulesSmsFilter.fromJson(
    File(RulesSmsFilter.rulesAsset).readAsStringSync(),
    '["il-post-delivery.example"]',
  );

  GuardianAlerts newAlerts() => GuardianAlerts(
    store: store,
    file: File('${dir.path}/${GuardianAlerts.fileName}'),
    messages: messages,
    now: () => now,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_alerts');
    store = GuardianStore(File('${dir.path}/${GuardianStore.fileName}'));
    messages = PhoneMessages();
    now = DateTime(2027, 1, 3, 17, 5);
    alerts = newAlerts();
  });
  tearDown(() => dir.delete(recursive: true));

  Future<Verdict> receive(
    String body, {
    String sender = _sender,
    bool isContact = false,
    ProtectionMode mode = ProtectionMode.filter,
    Verdict? server,
  }) async {
    final blocked = BlockedSendersStore(File('${dir.path}/blocked.json'));
    final verdict = await IncomingSmsHandler(
      filter: BlockedSendersFilter(rules, blocked),
      checkReputation: server == null ? null : (_, _) async => server,
      readMode: () async => mode,
      scamKindOf: rules.kindOf,
      onScamBlocked: alerts.scamBlocked,
      repository: FakeMessageRepository(),
      hiddenStore: HiddenStore(File('${dir.path}/${HiddenStore.fileName}')),
      lookupContact: (_) async => isContact ? 'Michal' : null,
      notify: (_, _, _) async {},
    ).handle(sender: sender, body: body, timestamp: now);
    if (messages.slow == null) await alerts.answered;
    return verdict;
  }

  group('what is sent', () {
    test('the time and the kind, and nothing of the message', () async {
      await store.write(_dana);
      expect(await receive(_parcel), Verdict.malicious);
      final (number, text) = messages.sent.single;
      expect(number, _dana.number);
      expect(
        text,
        'עדכון מאפליקציית SafeSMS: ב-3.1 בשעה 17:05 נחסמה אצלי הודעת הונאה. '
        'הסוג: תשלום על חבילה.',
      );
    });

    test('no text, sender or link, for every kind and language', () async {
      const bodies = {
        ScamKind.website: 'Secretword https://il-post-delivery.example/a7',
        ScamKind.parcel: 'Secretword parcel held release fee parcel.example/a7',
        ScamKind.account:
            'Secretword your account suspended verify bank.example/a7',
        ScamKind.payment:
            'Secretword card details update avoid suspension card.example/a7',
        ScamKind.prize: 'Secretword you won small payment prize.example/a7',
        ScamKind.tax: 'Secretword tax refund enter bank details tax.example/a7',
      };
      expect(bodies.keys, unorderedEquals(ScamKind.values));
      for (final language in ['he', 'ar']) {
        for (final MapEntry(key: kind, value: body) in bodies.entries) {
          messages.sent.clear();
          now = now.add(const Duration(hours: 2));
          await store.write(_dana, language: language);
          expect(await receive(body), Verdict.malicious, reason: body);
          final text = messages.sent.single.$2;
          expect(text, Strings.forLanguage(language).guardianAlert(kind, now));
          for (final private in [
            'Secretword',
            '.example',
            'http',
            'a7',
            _sender,
            '521234567',
          ]) {
            expect(text, isNot(contains(private)), reason: text);
          }
        }
      }
    });
  });

  group('when nothing is sent', () {
    test('without a guardian', () async {
      expect(await receive(_parcel), Verdict.malicious);
      await store.write(_dana);
      await store.clear();
      expect(await receive(_parcel), Verdict.malicious);
      expect(messages.sent, isEmpty);
    });

    test('for a message that is only suspicious', () async {
      await store.write(_dana);
      const body = 'הלוואה מיידית בלי ערבים https://loan.example/a';
      expect(await receive(body), Verdict.suspicious);
      expect(messages.sent, isEmpty);
    });

    test('for a stranger that strict mode hides', () async {
      await store.write(_dana);
      expect(
        await receive('שלום', mode: ProtectionMode.strict),
        Verdict.suspicious,
      );
      expect(messages.sent, isEmpty);
    });

    test('for a safe message and for a contact', () async {
      await store.write(_dana);
      expect(await receive('שלום'), Verdict.safe);
      expect(await receive(_parcel, isContact: true), Verdict.safe);
      expect(messages.sent, isEmpty);
    });

    test('for a sender the user blocked, unless it is a scam', () async {
      await store.write(_dana);
      BlockedSendersStore(File('${dir.path}/blocked.json')).block(_sender);
      expect(await receive('שלום'), Verdict.malicious);
      expect(messages.sent, isEmpty);
      expect(await receive(_parcel), Verdict.malicious);
      expect(messages.sent, hasLength(1));
    });
  });

  test('a website only the server knows is a known scam website', () async {
    await store.write(_dana);
    const body = 'שלום https://new-scam.example/a';
    expect(await receive(body, server: Verdict.malicious), Verdict.malicious);
    final website = Strings.he.scamKinds[ScamKind.website]!;
    expect(messages.sent.single.$2, contains(website));
  });

  group('at most one an hour', () {
    test('the ones between are counted in the next alert', () async {
      await store.write(_dana);
      await receive(_parcel);
      for (final minutes in [1, 20, 38]) {
        now = now.add(Duration(minutes: minutes));
        await receive(_parcel);
      }
      expect(messages.sent, hasLength(1));

      // Also after the app was closed.
      alerts = newAlerts();
      now = now.add(const Duration(minutes: 1));
      await receive(_parcel);
      expect(messages.sent, hasLength(2));
      expect(messages.sent.last.$2, endsWith('מאז העדכון הקודם: 3.'));

      now = now.add(const Duration(hours: 1));
      await receive(_parcel);
      expect(messages.sent, hasLength(3));
      expect(messages.sent.last.$2, isNot(contains('מאז העדכון הקודם')));
    });

    test('two at the same moment send one', () async {
      await store.write(_dana);
      await Future.wait([receive(_parcel), receive(_parcel)]);
      expect(messages.sent, hasLength(1));
    });

    test('a clock that was moved back does not stop the alerts', () async {
      await store.write(_dana);
      await receive(_parcel);
      now = now.subtract(const Duration(days: 30));
      await receive(_parcel);
      expect(messages.sent, hasLength(2));
    });

    test('another guardian starts afresh', () async {
      await store.write(_dana);
      await receive(_parcel);
      await receive(_parcel);
      await store.write(_gil);
      await receive(_parcel);
      expect(messages.sent.map((s) => s.$1), [_dana.number, _gil.number]);
      expect(messages.sent.last.$2, isNot(contains('מאז העדכון הקודם')));
    });
  });

  group('an alert that did not go out', () {
    Future<void> hiddenAllTheSame() async {
      final hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
      expect((await hidden.all()).single.verdict, 'malicious');
    }

    for (final (name, lose) in [
      ('without a signal', () => messages.signal = false),
      ('when the phone does not take it', () => messages.broken = true),
    ]) {
      test('$name is counted in the next one, at once', () async {
        await store.write(_dana);
        lose();
        expect(await receive(_parcel), Verdict.malicious);
        expect(messages.sent, hasLength(1));
        await hiddenAllTheSame();

        messages
          ..signal = true
          ..broken = false
          ..sent.clear();
        now = now.add(const Duration(minutes: 1));
        await receive(_parcel);
        expect(messages.sent.single.$2, endsWith('מאז העדכון הקודם: 1.'));

        // That one went out, so now the hour counts.
        now = now.add(const Duration(minutes: 1));
        await receive(_parcel);
        expect(messages.sent, hasLength(1));
      });
    }

    test('is tried again with every next scam', () async {
      await store.write(_dana);
      await receive(_parcel);
      now = now.add(const Duration(minutes: 61));
      messages.signal = false;
      await receive(_parcel);
      await receive(_parcel);
      messages
        ..signal = true
        ..sent.clear();
      await receive(_parcel);
      expect(messages.sent.single.$2, endsWith('מאז העדכון הקודם: 2.'));
    });

    test('a scam that comes before the answer waits for no one', () async {
      await store.write(_dana);
      messages.slow = Completer();
      await receive(_parcel);
      await receive(_parcel);
      expect(messages.sent, hasLength(1));
      messages.slow!.complete();
      await alerts.answered;
      messages.slow = null;

      now = now.add(const Duration(hours: 1));
      await receive(_parcel);
      expect(messages.sent.last.$2, endsWith('מאז העדכון הקודם: 1.'));
    });

    test('is not lost when the app is closed before the answer', () async {
      await store.write(_dana);
      final answer = messages.slow = Completer();
      await receive(_parcel);

      messages = PhoneMessages();
      alerts = newAlerts();
      await receive(_parcel);
      expect(messages.sent, isEmpty);
      now = now.add(const Duration(hours: 1));
      await receive(_parcel);
      expect(messages.sent.single.$2, endsWith('מאז העדכון הקודם: 2.'));
      answer.complete();
    });
  });

  test('a damaged record does not stop the alerts', () async {
    await store.write(_dana);
    final file = File('${dir.path}/${GuardianAlerts.fileName}');
    for (final content in ['', '{', '[]', '{"number":"+972500000201"}']) {
      messages.sent.clear();
      await file.writeAsString(content);
      await receive(_parcel);
      expect(messages.sent, hasLength(1), reason: content);
    }
  });
}
