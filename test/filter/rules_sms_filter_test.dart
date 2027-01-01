import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';

Sms sms(String body, {bool isContact = false}) => Sms(
  sender: '+972500000000',
  body: body,
  timestamp: DateTime(2026, 11, 27),
  isContact: isContact,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final rulesJson = File(RulesSmsFilter.rulesAsset).readAsStringSync();
  final blocklistJson = File(RulesSmsFilter.blocklistAsset).readAsStringSync();
  final definitions = (jsonDecode(rulesJson) as List)
      .cast<Map<String, dynamic>>();
  final examples =
      (jsonDecode(
                File('test/data/sprint0_rule_examples.json').readAsStringSync(),
              )
              as List)
          .cast<Map<String, dynamic>>();
  final filter = RulesSmsFilter.fromJson(rulesJson, blocklistJson);

  test('Sprint 0 has 10–20 rules, each with a synthetic test case', () {
    expect(definitions.length, inInclusiveRange(10, 20));
    expect(
      examples.map((e) => e['ruleId']).toSet(),
      definitions.map((r) => r['id']).toSet(),
    );
    expect(examples.length, definitions.length);
  });

  for (final definition in definitions) {
    final example = examples.singleWhere(
      (e) => e['ruleId'] == definition['id'],
    );
    final expected = Verdict.values.byName(definition['verdict'] as String);
    final isolated = RulesSmsFilter.fromJson(jsonEncode([definition]), '[]');

    test(
      '${definition['id']}: matches its example and permits its safe case',
      () {
        expect(isolated.decide(sms(example['body'] as String)), expected);
        expect(
          isolated.decide(sms(example['safeBody'] as String)),
          Verdict.safe,
        );
        expect(
          filter.decide(sms(example['body'] as String)),
          isNot(Verdict.safe),
        );
        expect(filter.decide(sms(example['safeBody'] as String)), Verdict.safe);
      },
    );

    test('${definition['id']}: saved contact always passes', () {
      expect(
        filter.decide(sms(example['body'] as String, isContact: true)),
        Verdict.safe,
      );
    });
  }

  test('bundled JSON loads through the Flutter asset bundle', () async {
    final bundled = RulesSmsFilter.fromJson(
      await rootBundle.loadString(RulesSmsFilter.rulesAsset),
      await rootBundle.loadString(RulesSmsFilter.blocklistAsset),
    );
    expect(
      bundled.decide(sms('שלום https://il-post-delivery.example/pay')),
      Verdict.malicious,
    );
  });

  test('meets classification targets on the available shared examples', () {
    final rows =
        jsonDecode(File('test/data/sms_dataset.json').readAsStringSync())
            as List;
    var unsafe = 0;
    var blocked = 0;
    for (final row in rows.cast<Map<String, dynamic>>()) {
      final result = filter.decide(
        Sms(
          sender: row['sender'] as String,
          body: row['body'] as String,
          timestamp: DateTime(2026, 11, 27),
          isContact: row['isContact'] as bool,
        ),
      );
      if (row['expected'] == 'safe') {
        expect(result, Verdict.safe, reason: row['id'] as String);
      } else {
        unsafe++;
        if (result != Verdict.safe) blocked++;
      }
    }
    expect(unsafe, greaterThan(0));
    expect(blocked / unsafe, greaterThanOrEqualTo(0.9));
  });

  test('every bundled host blocks links except from saved contacts', () {
    final hosts = (jsonDecode(blocklistJson) as List).cast<String>();
    expect(hosts, isNotEmpty);
    final uniqueHosts = hosts.map((host) => host.toLowerCase()).toSet();
    expect(uniqueHosts, hasLength(hosts.length));
    for (final host in hosts) {
      final link = 'https://$host/';
      expect(filter.decide(sms(link)), Verdict.malicious, reason: host);
      expect(filter.decide(sms('www.$host')), Verdict.malicious, reason: host);
      expect(
        filter.decide(sms(link, isContact: true)),
        Verdict.safe,
        reason: host,
      );
    }
  });

  test('official sites, shared shorteners and unrelated tenants pass', () {
    for (final host in [
      'israelpost.co.il',
      'www.iec.co.il',
      'service.kvish6.co.il',
      'www.pango.co.il',
      'www.leumi.co.il',
      'www.btl.gov.il',
      'www.max.co.il',
      'www.golf-il.co.il',
      'www.elal.com',
      'www.gov.il',
      'did.li',
      'bit.ly',
      'tinyurl.com',
      'replit.app',
      'another-project.replit.app',
    ]) {
      expect(filter.decide(sms('https://$host/')), Verdict.safe, reason: host);
    }
  });

  test('ordinary unknown links, brands, urgency and OTPs alone pass', () {
    for (final text in [
      'https://unlisted.example/news',
      'דואר ישראל: החבילה הגיעה לסניף',
      'Urgent: please call me',
      'קוד האימות שלך הוא 123456. אין למסור אותו לאיש.',
      'Your bank verification code is 123456. Do not share it.',
      '',
    ]) {
      expect(filter.decide(sms(text)), Verdict.safe, reason: text);
    }
  });

  test(
    'offline rules hold international hosts, including trusted subdomains',
    () {
      final offline = RulesSmsFilter.fromJson('[]', '[]');
      for (final text in [
        'דוגמה.co.il',
        'דוגמה.Com',
        'דוגמה.net',
        'مثال.org',
        'пример.рф',
        'pay.сom', // Cyrillic с
        'pαy.shop', // Greek α
        'пример.safe.example',
        'ה-OTP.com',
        'ה-OTP.אל:8443',
        'ה-OTP.אל/x',
        'https://בPartner.נתראה',
        'bücher.example',
        'pay.comשלום',
        'xn--bcher-kva.example',
        'מוכנה.Partner/x',
        'מוכנה.Partner/',
        'מוכנה.Partner./path',
        'מוכנה.Partner?ref=123',
        'מוכנה.Partner#section',
        'קבלה.docx:8443',
        'www.אושרה.Bank',
        'https://מוכנה.Partner',
        'пример.рф/x',
        'www.דוגמה.com/שלום',
        'https://مثال.com/track',
        'https://www.gov.il/a пример.рф:8080/x',
        'https://xn--bcher-kva.gov.il/x',
        'https://לgov.il/x',
        'пример。safe.example/x',
        'пример．рф',
        'whatsapp://send?text=https://пример.рф/x',
      ]) {
        expect(offline.decide(sms(text)), Verdict.suspicious, reason: text);
        expect(
          offline.decide(sms(text, isContact: true)),
          Verdict.safe,
          reason: text,
        );
      }
    },
  );

  test('a missing space or filename alone does not hide an SMS', () {
    for (final text in [
      'החשבונית מוכנה.Partner',
      'העסקה אושרה.Bank Leumi',
      'הקוד שלך מוכן.Google',
      'הקובץ קבלה.docx מחכה',
      'ההזמנה נשלחה.KSP',
      'הזינו את ה-OTP.אל תשתפו',
      'הזמנתך ב-KSP.להסרה השיבו 1',
      'תודה שקנית בPartner.נתראה',
      'הורידו את ה-App.תודה',
      'קוד ה-SMS.תקף לשעה',
      'كود ال-SMS.صالح لساعة',
      'המסמך מצורף.xlsx',
      'تمت العملية.Bank',
    ]) {
      expect(filter.decide(sms(text)), Verdict.safe, reason: text);
    }
  });

  test('offline rules hold a website written after an @', () {
    final offline = RulesSmsFilter.fromJson('[]', '[]');
    for (final text in [
      'לתשלום info@secure-pay.example/login',
      'לתשלום @secure-pay.example/login',
      'info@secure-pay.example?id=1',
      'info@secure-pay.example#pay',
      'info@secure-pay.example:8443',
      'info@secure-pay.example./login',
      'info＠secure-pay.example/login',
      'info%40secure-pay.example/login',
      'mailto:info@secure-pay.example/login',
      'dana.cohen/work@secure-pay.example/login',
      'www.dana.cohen@secure-pay.example/login',
      'info@192.0.2.1/login',
      'info@מוכנה.קום/כניסה',
      'info@secure-pay.example:0443/login',
      'info@secure-pay.example\u200E/login',
      'info@\u200Bsecure-pay.example/login',
      'info\u2060@secure-pay\u00AD.example\u061C/login',
      'https://www.gov.il/\u200Finfo@secure-pay.example/login',
      'https://www.gov.il/a info@secure-pay.example/login',
      'https://www.gov.il,info@secure-pay.example/login',
    ]) {
      expect(offline.decide(sms(text)), Verdict.suspicious, reason: text);
      expect(
        offline.decide(sms(text, isContact: true)),
        Verdict.safe,
        reason: text,
      );
      expect(
        offline.withoutOrganisations.decide(sms(text)),
        Verdict.safe,
        reason: text,
      );
    }
  });

  test('email addresses, handles and an @ inside a link still arrive', () {
    final offline = RulesSmsFilter.fromJson('[]', '[]');
    for (final text in [
      'dana.cohen@example.com',
      'mailto:dana.cohen@example.com',
      'dana.cohen+work@example.com.',
      '@dan.cohen',
      'כתבתם אל dana.cohen@example.com?',
      'dana.cohen@example.com?! תודה',
      'dana.cohen@example.com: תודה',
      'dana.cohen@example.com:0501234567',
      'Clinic: info@clinic.example:03-1234567',
      'Clinic: info@clinic.example:050-1234567',
      'Clinic: info@clinic.example:050 1234567',
      'Clinic: info@clinic.example:1-700-123456',
      'Clinic: info@clinic.example:03\u20111234567',
      '\u2066dana.cohen@example.com\u2069',
      'dana.cohen@example.com\u200F: תודה',
      'עגבניות @3.90/ק"ג',
      'https://www.example.com/@dana.cohen/video/1',
      'www.example.com/@dana.cohen/video/1',
      'ב-www.example.com/@dana.cohen/video/1',
      'example.com/@dana.cohen/video/1',
      'example.com/channel/@dana.cohen/videos',
      'www.example.com/pay?email=dana@example.org/a',
      'https://www.example.com/?mail=dana@example.org#top',
    ]) {
      expect(offline.decide(sms(text)), Verdict.safe, reason: text);
    }
  });

  test('ordinary text and international navigation remain safe offline', () {
    final offline = RulesSmsFilter.fromJson('[]', '[]');
    for (final text in [
      'היכנסו לgov.il/a.',
      'https://gov.il/a לפרטים ב-gov.il',
      'לפרטים.https://gov.il/a',
      'لديك موعد.للتفاصيل https://gov.il/a',
      'תודה.Dan https://www.gov.il/x',
      'מצורפת חשבונית.pdf לצפייה https://www.gov.il/x',
      'https://www.gov.il/דף?שם=דנה#صفحة',
      'https://www.gov.il/?next=https://пример.рф',
    ]) {
      expect(offline.decide(sms(text)), Verdict.safe, reason: text);
    }
  });

  final tinyRules = jsonEncode([
    {
      'id': 'urgent',
      'verdict': 'suspicious',
      'requiresLink': true,
      'allOf': [
        ['act now'],
      ],
    },
    {
      'id': 'fee',
      'verdict': 'malicious',
      'requiresLink': false,
      'allOf': [
        ['pay fee', 'send payment'],
        ['parcel'],
      ],
    },
  ]);

  test('all groups are required; any alternative in a group may match', () {
    final simple = RulesSmsFilter.fromJson(tinyRules, '[]');
    expect(simple.decide(sms('Pay fee')), Verdict.safe);
    expect(simple.decide(sms('Parcel is here')), Verdict.safe);
    expect(simple.decide(sms('Parcel: send payment')), Verdict.malicious);
  });

  test('normalizes case, whitespace and invisible formatting characters', () {
    final simple = RulesSmsFilter.fromJson(tinyRules, '[]');
    expect(simple.decide(sms('PARCEL: PA\u200bY\n\tFEE')), Verdict.malicious);
  });

  test('requiresLink rejects a text-only match', () {
    final simple = RulesSmsFilter.fromJson(tinyRules, '[]');
    expect(simple.decide(sms('Act now')), Verdict.safe);
    expect(
      simple.decide(sms('Act now https://unlisted.example')),
      Verdict.suspicious,
    );
  });

  test('malicious takes precedence regardless of JSON order', () {
    final text = sms('Act now, pay fee for parcel https://unlisted.example');
    final reversed = jsonEncode(
      (jsonDecode(tinyRules) as List).reversed.toList(),
    );
    for (final rules in [tinyRules, reversed]) {
      expect(
        RulesSmsFilter.fromJson(rules, '[]').decide(text),
        Verdict.malicious,
      );
    }
  });

  test('rejects malformed, duplicate or vacuous rules at initialization', () {
    final valid = (jsonDecode(tinyRules) as List).first as Map;
    for (final rules in [
      '{}',
      '[null]',
      jsonEncode([valid, valid]),
      jsonEncode([
        {...valid, 'allOf': []},
      ]),
      jsonEncode([
        {
          ...valid,
          'allOf': [[]],
        },
      ]),
      jsonEncode([
        {
          ...valid,
          'allOf': [
            [' '],
          ],
        },
      ]),
      jsonEncode([
        {...valid, 'verdict': 'safe'},
      ]),
      jsonEncode([
        {...valid, 'requiresLink': 'yes'},
      ]),
    ]) {
      expect(
        () => RulesSmsFilter.fromJson(rules, '[]'),
        throwsFormatException,
        reason: rules,
      );
    }
  });

  test('rejects blocklist entries that contain URL paths or empty labels', () {
    for (final domains in [
      '{}',
      '[null]',
      '["https://example.com/pay"]',
      '["example..com"]',
      '["-example.com"]',
    ]) {
      expect(
        () => RulesSmsFilter.fromJson('[]', domains),
        throwsFormatException,
      );
    }
  });
}
