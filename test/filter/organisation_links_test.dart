import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/organisation_links.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/cleanup_record.dart';
import 'package:safesms/sms/existing_sms_cleanup.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/release_hidden_sms.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String read(String path) => File(path).readAsStringSync();
  final namesJson = read(OrganisationLinks.namesAsset);
  final websitesJson = read(BundledWhitelist.websitesAsset);
  final links = OrganisationLinks.fromJson(namesJson, websitesJson);
  final before = RulesSmsFilter.fromJson(
    read(RulesSmsFilter.rulesAsset),
    read(RulesSmsFilter.blocklistAsset),
  );
  final filter = RulesSmsFilter.fromJson(
    read(RulesSmsFilter.rulesAsset),
    read(RulesSmsFilter.blocklistAsset),
    organisations: links,
  );
  Sms sms(String body, {bool isContact = false}) => Sms(
    sender: '0501234567',
    body: body,
    timestamp: DateTime(2026, 12, 22),
    isContact: isContact,
  );

  group('a mismatch is suspicious, never malicious:', () {
    for (final body in [
      'בנק לאומי: יש לך הודעה https://leumi-news.example/a',
      'הודעה מבנק הפועלים https://bankhapoalim.example/a',
      'ללקוחות בנק דיסקונט: discountbank.co.il.verify.example/x',
      'הבנק הבינלאומי https://fibi.example/a',
      'הביטוח הלאומי https://btl.example/a',
      'קופת חולים מאוחדת: מידע חדש https://bit.ly/abc',
      'הודעה מחברת צ׳יטה https://chita.example/a',
      'Bank  LEUMI: news https://leumi.example/a',
      'بنك لئومي https://leumi.example/a',
      'رسالة من البنك: بنك هبوعليم https://hapoalim.example/a',
      'בנק-לאומי: מידע חדש https://leumi-news.example/a',
      'מזרחי־טפחות: מידע חדש https://mizrahi.example/a',
      // One real link does not cover for another one.
      'בנק לאומי https://www.leumi.co.il/a https://other.example/b',
    ]) {
      test(body, () {
        expect(before.decide(sms(body)), Verdict.safe);
        expect(filter.decide(sms(body)), Verdict.suspicious);
      });
    }
  });

  for (final body in [
    'בנק לאומי: מידע חדש https://пример.рф/a',
    'בנק לאומי https://www.leumi.co.il/a https://пример.рф/a',
  ]) {
    test(
      'international host is held even without organisation checks: $body',
      () {
        expect(links.hasMismatch(body), isTrue);
        expect(before.decide(sms(body)), Verdict.suspicious);
        expect(filter.decide(sms(body)), Verdict.suspicious);
        expect(filter.withoutOrganisations.decide(sms(body)), Verdict.safe);
      },
    );
  }

  group('not a mismatch:', () {
    for (final body in [
      'בנק לאומי: הדוח החודשי https://www.leumi.co.il/a',
      'הביטוח הלאומי https://www.btl.gov.il/a',
      'דואר ישראל https://postil.co.il/a',
      "חברת צ'יטה: מעקב https://chitadelivery-cx.com/login",
      'הוט מובייל: החשבונית שלך https://www.hotmobile.co.il/a',
      'בזק בינלאומי: עדכון https://www.bezeqint.net/a',
      // A missing space, not a link.
      'תודה שבחרת בנק לאומי.נשמח לעזור',
      'בנק הפועלים: הקוד שלך 1234. בברכה.Bank',
      'בנק הפועלים: הקוד שלך 1234',
      // Another trusted organisation.
      'טופס לביטוח לאומי https://www.meuhedet.co.il/a',
      // Everyday words that look like a name.
      'מכבי תל אביב ניצחה https://news.example/a',
      'תוכנית לאומית לחיסכון https://news.example/a',
      'אסיפה כללית של הדיירים https://news.example/a',
      'קניתי פלאפון חדש https://shop.example/a',
      'דיסקונט ענק בחנות https://shop.example/a',
      'מחפש פרטנר לטניס https://club.example/a',
      'מבזק חדשות https://news.example/a',
      // The name is only inside the address.
      'מבצע https://shop.example/ksp',
      'כתבו אל technion@club.example או https://club.example/a',
    ]) {
      test(body, () => expect(filter.decide(sms(body)), Verdict.safe));
    }
  });

  test('a contact is always safe, and a blocklisted link stays malicious', () {
    const mismatch = 'בנק לאומי https://other.example/a';
    expect(filter.decide(sms(mismatch, isContact: true)), Verdict.safe);
    expect(
      filter.decide(sms('בנק לאומי https://il-post-delivery.example/pay')),
      Verdict.malicious,
    );
  });

  test('the setup cleanup does not use it: a message that is already on the '
      'phone and only mentions an organisation stays', () async {
    final cleanup = filter.withoutOrganisations;
    const old = 'הטכניון: טופס הרשמה לקורס https://forms.gle/abc';
    expect(filter.decide(sms(old)), Verdict.suspicious);

    final dir = await Directory.systemTemp.createTemp('safesms_organisations');
    addTearDown(() => dir.delete(recursive: true));
    final hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    final phone = [
      for (final body in [old, 'https://il-post-delivery.example/pay'])
        Message(
          id: body,
          address: '+972501234567',
          body: body,
          timestamp: DateTime(2026, 11, 12),
          isIncoming: true,
        ),
    ];
    final removed = await cleanExistingSms(
      filter: cleanup,
      hiddenStore: hidden,
      released: ReleasedMessages(File('${dir.path}/released')),
      readInbox: () async => List.of(phone),
      delete: (id) async => phone.removeWhere((m) => m.id == id),
      canReadContacts: () async => true,
      lookupContact: (_) async => null,
      record: CleanupRecord(
        File('${dir.path}/${CleanupRecord.fileName}'),
        changes: File('${dir.path}/changes'),
        rules: const [],
      ),
    );
    expect(removed, 1);
    expect(phone.single.body, old);
  });

  test('blocks no safe message of the project dataset', () {
    final rows = jsonDecode(read('test/data/sms_dataset.json')) as List;
    final flagged = <String>[];
    for (final row in rows.cast<Map<String, dynamic>>()) {
      final message = sms(
        row['body'] as String,
        isContact: row['isContact'] as bool,
      );
      if (row['expected'] == 'safe') {
        expect(
          filter.decide(message),
          before.decide(message),
          reason: '${row['id']}',
        );
      }
      if (links.hasMismatch(message.body)) flagged.add(row['id'] as String);
    }
    expect(flagged, ['scam-01', 'scam-06', 'scam-14', 'scam-16']);
  });

  test('the names load from the app itself', () async {
    final bundled = OrganisationLinks.fromJson(
      await rootBundle.loadString(OrganisationLinks.namesAsset),
      await rootBundle.loadString(BundledWhitelist.websitesAsset),
    );
    expect(bundled.hasMismatch('בנק לאומי https://other.example/a'), isTrue);
  });

  test('every organisation of the trusted websites has a name', () {
    Set<Object?> owners(String json) => {
      for (final entry in (jsonDecode(json) as List).cast<Map>())
        entry['owner'],
    };
    expect(owners(namesJson), owners(websitesJson));
  });

  test('rejects invalid files', () {
    for (final names in [
      '{}',
      '[1]',
      '[{"owner":"Nobody","names":["x"],"otherWebsites":[]}]',
      '[{"owner":"KSP","names":[],"otherWebsites":[]}]',
      '[{"owner":"KSP","names":[" "],"otherWebsites":[]}]',
      '[{"owner":"KSP","names":["ksp"]}]',
    ]) {
      expect(
        () => OrganisationLinks.fromJson(names, websitesJson),
        throwsFormatException,
        reason: names,
      );
    }
  });
}
