import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/reputation_filter.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';

Sms sms(String body, {bool contact = false}) => Sms(
  sender: '+972500000011',
  body: body,
  timestamp: DateTime.utc(2026, 12, 15),
  isContact: contact,
);

void main() {
  late HttpServer server;
  late String endpoint;
  late List<Object?> requests;
  late List<int> sourcePorts;
  late Future<void> Function(HttpResponse, String) respond;

  setUp(() async {
    requests = [];
    sourcePorts = [];
    respond = (response, hostname) async {
      response.write(jsonEncode({'verdict': hostname.split('.').first}));
    };
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    endpoint = 'http://127.0.0.1:${server.port}';
    server.listen((request) async {
      final payload = jsonDecode(await utf8.decoder.bind(request).join());
      requests.add(payload);
      sourcePorts.add(request.connectionInfo!.remotePort);
      expect(request.method, 'POST');
      expect(request.uri.path, '/check');
      expect(request.uri.hasQuery, isFalse);
      final hostname = (payload as Map<String, dynamic>)['hostname'] as String;
      expect(payload.keys, ['hostname']);
      await respond(request.response, hostname);
      await request.response.close();
    });
  });

  tearDown(() => server.close(force: true));

  ReputationFilter filter({Duration? timeout}) {
    final result = ReputationFilter.fromEndpoint(
      endpoint,
      timeout: timeout ?? const Duration(milliseconds: 650),
      allowLoopbackHttp: true,
    )!;
    addTearDown(result.close);
    return result;
  }

  group('one website, for the mini browser (#235)', () {
    test('returns what the server knows', () async {
      final checker = filter();
      expect(await checker.checkWebsite('safe.example'), Verdict.safe);
      expect(
        await checker.checkWebsite('malicious.example'),
        Verdict.malicious,
      );
      expect(await checker.checkWebsite('unknown.example'), isNull);
      expect(await checker.checkWebsite('suspicious.example'), isNull);
    });

    test('sends only the name', () async {
      await filter().checkWebsite('Shop.Safe.Example.');
      // The server above also checks that there is nothing else.
      expect(requests, [
        {'hostname': 'shop.safe.example'},
      ]);
    });

    test('sends nothing when it gets more than a name', () async {
      final checker = filter();
      for (final more in [
        'https://safe.example',
        'safe.example/private',
        'safe.example?mail=dana',
        'safe.example#private',
        'dana@safe.example',
        'safe.example:443',
        'safe.example private',
        'safe.example\nprivate',
        'safe.example\n',
        'private',
        '',
        '..',
        '192.168.1.1',
        '[::1]',
        'router.local',
        'דוגמה.example',
        '${'a.' * 130}example',
      ]) {
        expect(await checker.checkWebsite(more), isNull, reason: more);
      }
      expect(requests, isEmpty);
    });

    test('is unknown when the server is slow, broken or gone', () async {
      final late = Completer<void>();
      respond = (response, _) => late.future;
      final checker = filter(timeout: const Duration(milliseconds: 50));
      expect(await checker.checkWebsite('safe.example'), isNull);
      late.complete();
      respond = (response, _) async {
        response.statusCode = 500;
        response.write('{"verdict":"safe"}');
      };
      expect(await filter().checkWebsite('safe.example'), isNull);
      await server.close(force: true);
      expect(await filter().checkWebsite('safe.example'), isNull);
    });
  });

  group('link privacy and trust (#176)', () {
    setUp(() {
      respond = (response, _) async => response.write('{"verdict":"safe"}');
    });

    for (final address in [
      'пример.рф',
      'пример.рф:8080',
      'https://[::1]',
      'https://[2001:db8::1]:8443',
      'a.xn--p1ai',
      'a.xn--p1ai.',
      'xn--e1afmkfd.xn--p1ai:443',
      'ב-safe.example',
      'safe.example:99999999',
      '3.90',
    ]) {
      test(
        'keeps paths, queries and fragments private after $address',
        () async {
          final checker = filter();
          for (final tail in [
            '/?mail=john.smith.com',
            '?a=priv.example.com',
            '/x,priv.example.com',
            '#ref=priv.example.com',
            '/next=https://priv.example.com',
          ]) {
            requests.clear();
            await checker.check(sms('$address$tail'), Verdict.safe);
            expect(requests, isEmpty, reason: '$address$tail');
          }
        },
      );
    }

    test('blocks non-English hosts before any network request', () async {
      final checker = filter();
      for (final address in [
        'пример.рф/x',
        'пример.рф/?mail=dana.cohen@example.com',
        'https://пример.рф/abc',
        'דוגמה.ישראל',
        'דוגמה.Com',
        'דוגמה.co.il',
        'pay.сom',
        'pαy.shop',
        'пример.safe.example',
        'ה-OTP.com',
        'ה-OTP.אל:8443',
        'ה-OTP.אל/x',
        'https://בPartner.נתראה',
        'bücher.example',
        'pay.comשלום',
        'קבלה.docx:8443',
        'מוכנה.Partner/',
        'https://מוכנה.Partner',
        'www.אושרה.Bank',
        'пример.Com',
        'пример。safe.example/x',
        'пример．рф',
        'пример｡safe.example',
        'https://مثال.com/',
        'https://bücher.example/x',
        'pay.сom/account', // Cyrillic letter in the suffix.
        'https://пример/x',
        'https://xn--bcher-kva.example/x',
        'a.xn--p1ai',
        'https://www.gov.il https://exаmple.org/x', // Cyrillic а.
      ]) {
        expect(
          await checker.check(sms(address), Verdict.safe),
          Verdict.suspicious,
          reason: address,
        );
        expect(requests, isEmpty, reason: address);
      }
    });

    test('only the complete ASCII hostname leaves the phone', () async {
      final checker = filter();
      for (final text in [
        'https://Pay.Sub.Example/מסמך/שלי?שם=מיכל#פרטי',
        'pay.sub.example/وثيقة?next=hidden.example',
        'https://pay.sub.example/пример.рф',
        'whatsapp://send?text=https://pay.sub.example/مسار?x=priv.example',
        '(whatsapp://send?text=https://pay.sub.example/track)',
        '\u200fwhatsapp://send?text=https://pay.sub.example/track\u200f',
      ]) {
        requests.clear();
        expect(
          await checker.check(sms(text), Verdict.safe),
          Verdict.safe,
          reason: text,
        );
        expect(requests, [
          {'hostname': 'pay.sub.example'},
        ], reason: text);
      }
    });

    test(
      'partial, local and app addresses never expose a query value',
      () async {
        final checker = filter();
        for (final text in [
          'https://[::1/?mail=priv.example.com',
          '[::1]/?mail=priv.example.com',
          'https://safe.example(1)/?mail=john.smith.com',
          'localhost/?mail=priv.example.com',
          'safe.example..?a=priv.example.com',
          'whatsapp://send?a=priv.example.com',
        ]) {
          requests.clear();
          await checker.check(sms(text), Verdict.safe);
          expect(requests, isEmpty, reason: text);
        }
      },
    );

    test('a trusted site cannot clear an unreadable second address', () async {
      final checker = filter();
      for (final other in [
        'https://пример.рф/x',
        'пример.рф:8080/x',
        'xn--e1afmkfd.xn--p1ai?x',
        'https://[::1]/?a=priv.example.com',
      ]) {
        for (final body in [
          'https://www.gov.il/a $other',
          '$other https://www.gov.il/a',
        ]) {
          requests.clear();
          expect(
            await checker.check(sms(body), Verdict.safe),
            Verdict.suspicious,
            reason: body,
          );
          if (other.contains('[::1]')) {
            expect(requests, [
              {'hostname': 'www.gov.il'},
            ], reason: body);
          } else {
            expect(requests, isEmpty, reason: body);
          }
        }
      }
    });

    test('ordinary email and mailto links stay private and safe', () async {
      final checker = filter();
      for (final address in [
        'dana.cohen@example.com',
        'dana.cohen+work@example.com',
        'mailto:dana.cohen@example.org',
        'MAILTO:dana.cohen+work@example.org',
        'dana.cohen_1%home-office@example.co.il.',
        'dana.cohen@example.com: thanks',
        'דוא"ל dana.cohen@example.com\u200f',
        '\u2066dana.cohen@example.com\u2069',
        'dana.cohen@example.com\u2069',
        'dana.cohen@example.com؟',
        '@dan.cohen',
      ]) {
        requests.clear();
        expect(
          await checker.check(sms(address), Verdict.safe),
          Verdict.safe,
          reason: address,
        );
        expect(requests, isEmpty, reason: address);
        final body = '$address https://ok.example/path';
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.safe,
          reason: body,
        );
        expect(requests, [
          {'hostname': 'ok.example'},
        ], reason: body);
      }
    });

    for (final body in [
      'החבילה ממתינה secure-pay.example @support',
      'לתשלום secure-pay.example @ il.co',
      'לתשלום *secure-pay.example/login@il.co',
      'לתשלום "secure-pay.example/login" @il.co',
      'OK (secure-pay.example/login) @support',
      'לתשלום info@secure-pay.example/login',
      'לתשלום @secure-pay.example/login',
      'לתשלום info @ secure-pay.example/login',
      'info@secure-pay.example?id=1',
      'info@secure-pay.example#pay',
      'info@secure-pay.example:8443',
    ]) {
      test('holds a link beside @ without a lookup: $body', () async {
        final checker = filter();
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.suspicious,
        );
        expect(requests, isEmpty);
        expect(hasOnlyCheckableLinks(body), isFalse);

        final besideTrusted = 'https://www.gov.il/a $body';
        expect(
          await checker.check(sms(besideTrusted), Verdict.safe),
          Verdict.suspicious,
        );
        expect(requests, [
          {'hostname': 'www.gov.il'},
        ]);
      });
    }

    test('a possible website in an email is held without a lookup', () async {
      final checker = filter();
      for (final body in [
        '"dana.cohen work"@example.com',
        'dana.cohen%40example.com',
        'dana.cohen @ example.com',
        'dana.cohen (work)@example.com',
        'mailto:www.dana.cohen/work@example.org',
        'MAILTO:dana.cohen#work@example.org',
        'secure-pay.example@support',
        'secure-pay.example@ il.co',
        'secure-pay.example@il.co_invalid',
        'secure-pay.example@il.co..bad',
        'secure-pay.example@il.co:8443',
        'MAILTO: secure-pay.example@il.co',
        'secure-pay.example＠il.co',
        'secure-pay.example﹫il.co',
        '\u2066dana.cohen#work@example.com\u2069',
        '\u200fdana.cohen#work@example.com',
        'dana.cohen#work@example.com',
        'dana.cohen/work@example.com',
        'dana.cohen?work@example.com',
        'dana.cohen#work@[192.0.2.1]',
        'dana.cohen#work%40example.com',
        'dana.cohen#work＠example.com',
        'החבילה ממתינה secure-pay.example/login@il.co',
        'לתשלום secure-pay.example/pay/id@post.co',
      ]) {
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.suspicious,
          reason: body,
        );
        expect(requests, isEmpty, reason: body);
      }
    });

    test(
      'a trusted or safe site cannot clear a possible link in an email',
      () async {
        final checker = filter();
        for (final body in [
          'אישור https://www.gov.il/a secure-pay.example/login@il.co',
          'https://www.gov.il,dana.cohen#work@example.com',
          'dana.cohen#work@example.com,https://www.gov.il/path',
          'www.gov.il/path dana.cohen#work@example.org',
        ]) {
          requests.clear();
          expect(
            await checker.check(sms(body), Verdict.safe),
            Verdict.suspicious,
            reason: body,
          );
          expect(requests, [
            {'hostname': 'www.gov.il'},
          ], reason: body);
        }
      },
    );

    test('adjacent email and web addresses remain separate', () async {
      final checker = filter();
      for (final body in [
        'https://ok.example,dana.cohen@example.com',
        'dana.cohen@example.com,https://ok.example/path',
        'ok.example/@account',
        'ok.example/pay?email=dana.cohen@example.org',
      ]) {
        requests.clear();
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.safe,
          reason: body,
        );
        expect(requests, [
          {'hostname': 'ok.example'},
        ], reason: body);
      }
      requests.clear();
      expect(
        await checker.check(sms('bit.ly/ab?email=a@b.com'), Verdict.safe),
        Verdict.suspicious,
      );
      expect(requests, [
        {'hostname': 'bit.ly'},
      ]);
    });

    test('email in navigation leaves the real web host intact', () async {
      final checker = filter();
      for (final body in [
        'www.example.com/pay?email=dana.cohen@example.org',
        'www.example.com/@account',
        'https://www.example.com/?mail=dana.cohen@example.org',
        'https://www.example.com/#dana.cohen@example.org',
        'www.example.com/path dana.cohen@example.org',
      ]) {
        requests.clear();
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.safe,
          reason: body,
        );
        expect(requests, [
          {'hostname': 'www.example.com'},
        ], reason: body);
      }
    });

    test('ordinary dotted text does not trigger a lookup or a hold', () async {
      final checker = filter();
      for (final body in [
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
      ]) {
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.safe,
          reason: body,
        );
        expect(requests, isEmpty, reason: body);
      }
    });

    test('ordinary text beside a safe link does not hide the SMS', () async {
      final checker = filter();
      for (final body in [
        'Questions? support@gmail.com https://www.gov.il/track',
        'תודה.Dan https://www.gov.il/x',
        'הורידו את ה-App.תודה https://www.gov.il/x',
        'החשבונית מוכנה.Partner https://www.gov.il/x',
        'הקובץ קבלה.docx מחכה https://www.gov.il/x',
        'מצורפת חשבונית.pdf לצפייה https://www.gov.il/x',
        'https://www.gov.il/x @dan.cohen',
        'https://www.gov.il:443/report @dan.cohen',
        'www.gov.il @dan.cohen',
        'נא להביא ת.ז לתור https://www.gov.il/a',
        'נא להביא ת.ז? https://www.gov.il/a',
        'חשבונית.pdf? https://www.gov.il/a',
        'לפרטים.https://www.gov.il/a',
        'لديك موعد.للتفاصيل https://www.gov.il/a',
      ]) {
        requests.clear();
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.safe,
          reason: body,
        );
        expect(requests, [
          {'hostname': 'www.gov.il'},
        ], reason: body);
      }
    });

    test('explicit links after text still get the server verdict', () async {
      final checker = filter();
      respond = (response, _) async =>
          response.write('{"verdict":"malicious"}');
      for (final prefix in ['hello?', 'foo://', 'ת.ז/', '3.90/']) {
        requests.clear();
        final body = '${prefix}https://evil.example/x';
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.malicious,
          reason: body,
        );
        expect(requests, [
          {'hostname': 'evil.example'},
        ], reason: body);
      }
    });

    test(
      'a trusted hostname cannot undo an unreadable or malicious link',
      () async {
        final temp = await Directory.systemTemp.createTemp('reputation_');
        addTearDown(() => temp.delete(recursive: true));
        final hidden = HiddenStore(File('${temp.path}/hidden'));
        final handler = IncomingSmsHandler(
          filter: RulesSmsFilter.fromJson('[]', '[]'),
          checkReputation: filter().check,
          readWhitelist: () async => Whitelist(
            const BundledWhitelist(domains: {'gov.il'}),
            const PersonalWhitelist(websites: ['evil.example']),
          ),
          repository: FakeMessageRepository(),
          hiddenStore: hidden,
          lookupContact: (_) async => null,
          notify: (_, _, _) async => fail('An unverified link was delivered'),
        );
        Future<Verdict> receive(String body) => handler.handle(
          sender: '+15550176000',
          body: body,
          timestamp: DateTime.utc(2026, 12, 23),
        );

        for (final other in [
          'https://пример.рф/x',
          'пример.рф:8080/x',
          'xn--e1afmkfd.xn--p1ai?x',
          'https://[::1]/x',
          'https://xn--bcher-kva.gov.il/x',
        ]) {
          expect(
            await receive('https://www.gov.il/a $other'),
            Verdict.suspicious,
            reason: other,
          );
        }
        respond = (response, _) async =>
            response.write('{"verdict":"malicious"}');
        for (final prefix in ['ת.ז/', '3.90/']) {
          expect(
            await receive('${prefix}https://evil.example/x'),
            Verdict.malicious,
            reason: prefix,
          );
        }
        expect(await hidden.all(), hasLength(7));
      },
    );

    test('long, unbroken input cannot exhaust the stack', () async {
      final checker = filter();
      for (final text in ['1.2/' * 4000, 'a' * 10000]) {
        expect(await checker.check(sms(text), Verdict.safe), Verdict.safe);
      }
      expect(requests, isEmpty);
    });
  });

  test('reuses the connection across messages', () async {
    final checker = filter();
    for (var i = 0; i < 2; i++) {
      expect(
        await checker.check(sms('safe.example/path?message=$i'), Verdict.safe),
        Verdict.safe,
      );
    }
    expect(sourcePorts, hasLength(2));
    expect(sourcePorts.toSet(), hasLength(1));
  });

  test('only the full hostname leaves the phone, once per SMS', () async {
    final verdict = await filter().check(
      sms(
        'Private text https://SAFE.Pay2.Example.:443/user/1234?q=secret#private '
        'safe.pay2.example/other?next=https://private.example '
        'safe.pay2.example/one safe.pay2.example/two safe.pay2.example/three',
      ),
      Verdict.safe,
    );
    expect(verdict, Verdict.safe);
    expect(requests, [
      {'hostname': 'safe.pay2.example'},
    ]);
  });

  test(
    'a trusted link cannot hide a second site inside the discarded text',
    () async {
      respond = (response, _) async => response.write('{"verdict":"safe"}');
      final checker = filter();
      for (final body in [
        'https://www.gov.il/info,https://club.example/visit',
        '(https://www.gov.il/info)club.example/visit',
        'www.gov.il/info;club.example',
        'https://www.gov.il/?items=a,private.example',
        'https://www.gov.il/info#details]club.example',
        'https://www.gov.il/info،https://club.example',
      ]) {
        requests.clear();
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.suspicious,
          reason: body,
        );
        expect(requests, [
          {'hostname': 'www.gov.il'},
        ], reason: body);
      }
    },
  );

  test('a pathless first URL cannot swallow the next URL scheme', () async {
    final result = await filter().check(
      sms('https://safe.example,https://unknown.example/visit'),
      Verdict.safe,
    );
    expect(result, Verdict.suspicious);
    expect(
      requests,
      unorderedEquals([
        {'hostname': 'safe.example'},
        {'hostname': 'unknown.example'},
      ]),
    );
  });

  test('punctuation alone and ordinary URL parameters remain safe', () async {
    final result = await filter().check(
      sms(
        '(https://safe.example/info), https://safe.example/file.pdf '
        'https://safe.example/report?ids=1,2,3 '
        'safe.example/?next=https://private.example/path',
      ),
      Verdict.safe,
    );
    expect(result, Verdict.safe);
    expect(requests, [
      {'hostname': 'safe.example'},
    ]);
  });

  test(
    'punctuation inside a path or query cannot expose a nested host',
    () async {
      final checker = filter();
      await checker.check(
        sms(
          'https://safe.example/?ids=a,private.example '
          'safe.example/a;(https://private.example) '
          '192.0.2.1/?next=https://hidden.example '
          'https://127.0.0.1/?next=https://internal.example',
        ),
        Verdict.safe,
      );
      expect(requests, [
        {'hostname': 'safe.example'},
      ]);
    },
  );

  test(
    'the hostname alone cannot certify HTTP or a non-standard port',
    () async {
      final checker = filter();
      for (final body in [
        'http://safe.example',
        'https://safe.example:8443/pay',
        'https://safe.example/a http://safe.example/b',
        'https://safe.example:8443/a safe.example/b',
      ]) {
        requests.clear();
        expect(
          await checker.check(sms(body), Verdict.safe),
          Verdict.suspicious,
        );
        expect(requests, [
          {'hostname': 'safe.example'},
        ]);
      }
    },
  );

  test('shared platforms and shorteners never qualify for Checked', () async {
    final checker = filter();
    respond = (response, _) async => response.write('{"verdict":"safe"}');
    for (final host in [
      'bit.ly',
      'did.li',
      'tinyurl.com',
      'sites.google.com',
      'docs.google.com',
      'forms.google.com',
      'forms.gle',
      'tenant.github.io',
      'www.google.com',
      't.me',
      'ow.ly',
      'tenant.pages.dev',
      'bucket.s3.amazonaws.com',
      'a.BIT.LY.',
    ]) {
      expect(websiteToTrust(host), isNull, reason: host);
      expect(isSharedLinkHost(host), isTrue, reason: host);
      expect(
        await checker.check(sms('https://$host/forms/view'), Verdict.safe),
        Verdict.suspicious,
        reason: host,
      );
    }
    for (final host in [
      'notbit.ly',
      'bit.ly.example',
      'gov.il',
      'www.gov.il',
    ]) {
      expect(isSharedLinkHost(host), isFalse, reason: host);
    }
    expect(
      await checker.check(sms('safe.example bit.ly/a'), Verdict.safe),
      Verdict.suspicious,
    );
  });

  test(
    'malicious beats an unverified link, including on shared hosts',
    () async {
      final checker = filter();
      for (final body in [
        'malicious.bit.ly/abc',
        'http://malicious.example',
        'bit.ly/abc malicious.example',
        'https://malicious.example/pay,https://private.example',
      ]) {
        expect(await checker.check(sms(body), Verdict.safe), Verdict.malicious);
      }
    },
  );

  test(
    'keeps local blocks, saved senders and messages without links offline',
    () async {
      final checker = filter();
      expect(
        await checker.check(
          sms('malicious.example', contact: true),
          Verdict.safe,
        ),
        Verdict.safe,
      );
      expect(
        await checker.check(sms('example.com/safe'), Verdict.malicious),
        Verdict.malicious,
      );
      expect(
        await checker.check(sms('example.com/safe'), Verdict.suspicious),
        Verdict.suspicious,
      );
      expect(
        await checker.check(sms('Meet me at noon'), Verdict.safe),
        Verdict.safe,
      );
      expect(requests, isEmpty);
    },
  );

  test('one unknown or suspicious host holds the entire SMS', () async {
    final checker = filter();
    for (final host in ['unknown.example', 'suspicious.example']) {
      expect(
        await checker.check(sms('safe.example $host'), Verdict.safe),
        Verdict.suspicious,
      );
    }
    expect(requests, hasLength(4));
  });

  test('a malicious URL wins even if another response stalls', () async {
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    respond = (response, hostname) async {
      if (hostname == 'stall.example') await release.future;
      response.write('{"verdict":"malicious"}');
    };
    expect(
      await filter().check(
        sms('stall.example malicious.example'),
        Verdict.safe,
      ),
      Verdict.malicious,
    );
  });

  test('one budget covers connection and body for all links', () async {
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    respond = (response, _) async {
      response.write('{"verdict":');
      await response.flush();
      await release.future;
    };
    final stopwatch = Stopwatch()..start();
    final verdict = await filter(
      timeout: const Duration(milliseconds: 100),
    ).check(sms('example.com/stall example.org/stall'), Verdict.safe);
    expect(verdict, Verdict.suspicious);
    expect(requests, hasLength(2));
    expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 600)));
  });

  test('a switched-off service blocks an unknown link', () async {
    await server.close(force: true);
    expect(
      await filter().check(sms('example.com/unknown'), Verdict.safe),
      Verdict.suspicious,
    );
  });

  test(
    'errors, redirects, malformed and oversized responses fail closed',
    () async {
      respond = (response, hostname) async {
        switch (hostname) {
          case 'error.example':
            response.statusCode = 503;
          case 'redirect.example':
            response.statusCode = 307;
            response.headers.set('location', '$endpoint/other');
          case 'oversized.example':
            response.write('x' * 4097);
          default:
            response.write('{');
        }
      };
      for (final host in ['error', 'redirect', 'malformed', 'oversized']) {
        expect(
          await filter().check(sms('$host.example'), Verdict.safe),
          Verdict.suspicious,
        );
      }
      expect(requests, hasLength(4));
    },
  );

  test(
    'private targets, credentials and malformed targets stay local',
    () async {
      final checker = filter();
      final longHost = List.filled(5, 'a' * 51).join('.');
      expect(
        await checker.check(
          sms(
            'https://192.168.0.1/path private.local/path 999.999.999.999 '
            'https://bank.example:99999/path https://bank.example:0/path '
            'https://$longHost/ https://user:secret@example.com/path',
          ),
          Verdict.safe,
        ),
        Verdict.suspicious,
      );
      expect(
        await checker.check(
          sms('https://bank.example:99999999999999999999999999/'),
          Verdict.safe,
        ),
        Verdict.suspicious,
      );
      expect(requests, isEmpty);
    },
  );

  test('extra hosts cannot bypass the per-message request limit', () async {
    final urls = List.generate(5, (i) => 'safe.$i.example/pay');
    expect(
      await filter().check(sms(urls.join(' ')), Verdict.safe),
      Verdict.suspicious,
    );
    expect(requests, hasLength(4));
  });

  test(
    'blank endpoint is offline and invalid configuration fails closed',
    () async {
      expect(ReputationFilter.fromEndpoint(''), isNull);
      final invalid = ReputationFilter.fromEndpoint('http://example.com')!;
      addTearDown(invalid.close);
      expect(
        await invalid.check(sms('example.com/safe'), Verdict.safe),
        Verdict.suspicious,
      );
      expect(await invalid.check(sms('See you'), Verdict.safe), Verdict.safe);
    },
  );
}
