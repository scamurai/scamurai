import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sender_trust.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';

void main() {
  final bundled = BundledWhitelist.fromJson(
    File(BundledWhitelist.sendersAsset).readAsStringSync(),
    File(BundledWhitelist.websitesAsset).readAsStringSync(),
  );

  test(
    'Checked excludes international and shared hosts but allows Unicode paths',
    () {
      expect(hasOnlyCheckableLinks('https://xn--bcher-kva.gov.il/x'), isFalse);
      expect(
        hasOnlyCheckableLinks('https://www.gov.il https://пример.рф/x'),
        isFalse,
      );
      expect(hasOnlyCheckableLinks('https://sub.ow.ly/x'), isFalse);
      expect(hasOnlyCheckableLinks('https://www.gov.il/מסמך.pdf'), isTrue);
    },
  );

  group('the bundled list', () {
    test('knows the trusted senders, and only whole names', () {
      final list = Whitelist(bundled, const PersonalWhitelist());
      SenderTrust trustOf(String sender) =>
          list.trustOf(sender, isContact: false);
      expect(trustOf('BituahLeumi'), SenderTrust.trustedSender);
      expect(trustOf('israel_post'), SenderTrust.trustedSender);
      expect(trustOf('Leumi'), SenderTrust.trustedSender);
      // The health fund writes its name both ways.
      expect(trustOf('Leumit'), SenderTrust.trustedSender);
      expect(trustOf('LEUMIT'), SenderTrust.trustedSender);
      expect(trustOf('Leumi-Info'), SenderTrust.unknown);
      // The name a real scam in the dataset used.
      expect(trustOf('IsraelPost'), SenderTrust.unknown);
      expect(trustOf('+972501234567'), SenderTrust.unknown);
    });

    test('has every website the server trusts', () {
      final server = File('server/src/trusted_domains.mjs').readAsStringSync();
      final parts = server.split('TRUSTED_HOSTS');
      Set<String> entries(String text) => {
        for (final match in RegExp(
          r"^  '([^']+)',",
          multiLine: true,
        ).allMatches(text))
          match[1]!,
      };
      final domains = entries(parts[0]);
      expect(domains, contains('gov.il'));
      expect(bundled.domains, containsAll(domains));
      expect(bundled.hosts, entries(parts[1]));
    });

    test('an entry without a source is refused', () {
      expect(
        () => BundledWhitelist.fromJson(
          '[{"sender":"Bank","owner":"Bank","source":" "}]',
          '[]',
        ),
        throwsFormatException,
      );
    });
  });

  test('trusted websites: subdomains only where listed', () {
    final list = Whitelist(
      bundled,
      const PersonalWhitelist(websites: ['clinic.example']),
    );
    expect(list.trustsWebsite('www.btl.gov.il'), isTrue);
    expect(list.trustsWebsite('ksp.co.il'), isTrue);
    expect(list.trustsWebsite('other.ksp.co.il'), isFalse);
    expect(list.trustsWebsite('my.clinic.example'), isTrue);
    expect(list.trustsWebsite('notclinic.example'), isFalse);
    expect(list.trustsLinksIn('https://clinic.example/a'), isTrue);
    expect(list.trustsLinksIn('clinic.example or evil.example'), isFalse);
    expect(list.trustsLinksIn('no link'), isFalse);
  });

  test('a trusted link cannot clear a hidden dotted name beside @', () {
    final list = Whitelist(bundled, const PersonalWhitelist());
    for (final body in [
      'https://gov.il/a *secure-pay.example/login@il.co',
      'https://gov.il/a OK (secure-pay.example/login) @support',
      'gov.il @support',
      'https://gov.il/a "dana.cohen work"@example.com',
      'https://gov.il/a info@secure-pay.example/login',
      'https://gov.il/a @secure-pay.example/login',
    ]) {
      expect(list.trustsLinksIn(body), isFalse, reason: body);
      expect(hasOnlyCheckableLinks(body), isFalse, reason: body);
    }
    const ordinary = 'https://gov.il/a dana.cohen+work@example.com';
    expect(list.trustsLinksIn(ordinary), isTrue);
    expect(hasOnlyCheckableLinks(ordinary), isTrue);
  });

  test('a link the app cannot read is never trusted', () {
    final list = Whitelist(bundled, const PersonalWhitelist());
    for (final text in [
      'https://gov.il/a https://пример.рф/x',
      'https://gov.il/a,https://пример.рф/x',
      'gov.il пример.рф',
      'gov.il пример.com',
      'gov.il דוגמה.ישראל',
      'gov.il https:/other.example',
      'gov.il ftp://other.example/x',
      'gov.il www.пример.рф',
      'gov.il ב-other.example',
      'gov.il ב-other.exampleשלום',
      'gov.il דוגמה.co.il',
      'gov.il пример.РФ',
      'gov.il उदाहरण.भारत',
      'gov.il xn--e1afmkfd.xn--p1ai',
      'https://xn--bcher-kva.gov.il/x',
      'https://gov.il/a\u200Eпример.рф',
    ]) {
      expect(list.trustsLinksIn(text), isFalse, reason: text);
    }
    for (final text in [
      'https://gov.il/a לפרטים ב-gov.il',
      'היכנסו לgov.il/a.',
      'https://www.gov.il/he/דף תודה',
      'שלום. לפרטים: https://gov.il/a?b=1.5',
      'נא להביא ת.ז לתור https://gov.il/a',
      'נא להביא ת.ז. https://gov.il/a',
      'לתשלום 120.50 ש.ח https://gov.il/a',
      'ד.נ. גליל עליון, https://gov.il/a',
      'התור נקבע.לפרטים https://gov.il/a',
      'התור נקבע ל-24.12.נא לאשר: https://gov.il/a',
      'لديك موعد.للتفاصيل https://gov.il/a',
      'запись в г.Хайфа https://gov.il/a',
      'לפרטים.https://gov.il/a',
      'https://gov.il/מסמך.pdf',
      'www.gov.il/מסמך.pdf',
      'Questions? support@gmail.com https://www.gov.il/track',
      'תודה.Dan https://www.gov.il/x',
      'החשבונית מוכנה.Partner https://www.gov.il/x',
      'הקובץ קבלה.docx מחכה https://www.gov.il/x',
      'מצורפת חשבונית.pdf לצפייה https://www.gov.il/x',
      'https://www.gov.il/x @dan.cohen',
      'www.gov.il/דף?next=https://other.example',
      'www.gov.il/דף?next=https://пример.рф',
    ]) {
      expect(list.trustsLinksIn(text), isTrue, reason: text);
    }
  });

  test('a whitelisted sender with a blocklisted link is still blocked', () {
    final filter = RulesSmsFilter.fromJson(
      File(RulesSmsFilter.rulesAsset).readAsStringSync(),
      File(RulesSmsFilter.blocklistAsset).readAsStringSync(),
    );
    final list = Whitelist(
      bundled,
      const PersonalWhitelist(senders: ['VillageDelivery']),
    );
    for (final sender in ['israel_post', 'VillageDelivery']) {
      expect(list.trustOf(sender, isContact: false).isKnown, isTrue);
      final sms = Sms(
        sender: sender,
        body: 'https://il-post-delivery.example/pay',
        timestamp: DateTime(2026, 12, 21),
        isContact: false,
      );
      expect(filter.decide(sms), Verdict.malicious, reason: sender);
    }
  });

  test('websiteToTrust takes one website that has one owner', () {
    expect(websiteToTrust(' https://www.Clinic.co.il/a?b=1 '), 'clinic.co.il');
    expect(websiteToTrust('my.clinic.co.il'), 'my.clinic.co.il');
    for (final refused in [
      '',
      'clinic',
      'co.il',
      '192.168.1.1',
      'http://10.0.0.1/',
      'someone@clinic.co.il',
      'a.co.il b.co.il',
      'bit.ly/abc',
      'someone.github.io',
      'sites.google.com/view/x',
      'ow.ly/x',
      's.id/x',
      'bucket.s3.amazonaws.com',
      'org.uk',
      'com.au',
    ]) {
      expect(websiteToTrust(refused), isNull, reason: refused);
    }
  });

  group('PersonalWhitelistStore', () {
    late Directory dir;
    late File file;
    late PersonalWhitelistStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('safesms_whitelist');
      file = File('${dir.path}/${PersonalWhitelistStore.fileName}');
      store = PersonalWhitelistStore(file);
    });
    tearDown(() => dir.delete(recursive: true));

    test('is empty at first', () async {
      final list = await store.read();
      expect(list.senders, isEmpty);
      expect(list.websites, isEmpty);
    });

    test('keeps what was added, for another reader too', () async {
      expect(await store.addSender(' VillageDelivery '), isTrue);
      expect(await store.addWebsite('https://clinic.example/x'), isTrue);
      final list = await PersonalWhitelistStore(File(file.path)).read();
      expect(list.senders, ['VillageDelivery']);
      expect(list.websites, ['clinic.example']);
    });

    test('one sender in two spellings is kept once', () async {
      await store.addSender('050-123-4567');
      await store.addSender('+972501234567');
      expect((await store.read()).senders, ['+972501234567']);
      await store.removeSender('(050) 123-4567');
      expect((await store.read()).senders, isEmpty);
    });

    test('a removed website is no longer trusted', () async {
      await store.addWebsite('clinic.example');
      await store.removeWebsite('clinic.example');
      expect((await store.read()).websites, isEmpty);
    });

    test('refuses a blank sender and a shared website', () async {
      expect(await store.addSender(' '), isFalse);
      expect(await store.addWebsite('bit.ly/x'), isFalse);
      expect(await file.exists(), isFalse);
    });

    test('changes at the same moment are all kept', () async {
      await Future.wait([
        for (var i = 0; i < 20; i++)
          PersonalWhitelistStore(File(file.path)).addSender('Sender$i'),
      ]);
      expect((await store.read()).senders, hasLength(20));
    });

    test('a damaged file reads as empty and can be written again', () async {
      for (final content in ['', '{', '[]', '{"senders":1}']) {
        await file.writeAsString(content);
        expect((await store.read()).senders, isEmpty, reason: content);
      }
      await file.writeAsBytes([0xff, 0xfe]);
      expect((await store.read()).senders, isEmpty);
      await store.addSender('VillageDelivery');
      expect((await store.read()).senders, ['VillageDelivery']);
    });
  });
}
