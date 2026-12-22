import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/reputation_filter.dart';
import 'package:safesms/filter/sms_filter.dart';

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
      'a.BIT.LY.',
    ]) {
      expect(isSharedLinkHost(host), isTrue, reason: host);
      expect(
        await checker.check(sms('https://$host/forms/view'), Verdict.safe),
        Verdict.suspicious,
        reason: host,
      );
    }
    for (final host in ['notbit.ly', 'bit.ly.example', 'www.google.com']) {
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
