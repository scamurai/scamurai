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
  late Future<void> Function(HttpResponse, Uri) respond;

  setUp(() async {
    requests = [];
    sourcePorts = [];
    respond = (response, url) async {
      response.write(jsonEncode({'verdict': url.path.substring(1)}));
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
      final url = Uri.parse((payload as Map<String, dynamic>)['url'] as String);
      await respond(request.response, url);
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
        await checker.check(sms('example.com/safe?message=$i'), Verdict.safe),
        Verdict.safe,
      );
    }
    expect(sourcePorts, hasLength(2));
    expect(sourcePorts.toSet(), hasLength(1));
  });

  test('sends only the deduplicated URLs without fragments', () async {
    final verdict = await filter().check(
      sms(
        'Private text www.example.com/safe?q=1#private-fragment '
        'https://www.example.com/safe?q=1',
      ),
      Verdict.safe,
    );
    expect(verdict, Verdict.safe);
    expect(requests, [
      {'url': 'https://www.example.com/safe?q=1'},
    ]);
  });

  test(
    'keeps local blocks, saved senders and messages without links offline',
    () async {
      final checker = filter();
      expect(
        await checker.check(
          sms('example.com/malicious', contact: true),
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

  test('a single unknown URL blocks a multi-link message', () async {
    expect(
      await filter().check(
        sms('example.com/safe example.com/unknown'),
        Verdict.safe,
      ),
      Verdict.suspicious,
    );
    expect(requests, hasLength(2));
  });

  test('a malicious URL wins even if another response stalls', () async {
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    respond = (response, url) async {
      if (url.path == '/stall') await release.future;
      response.write('{"verdict":"malicious"}');
    };
    expect(
      await filter().check(
        sms('example.com/stall example.org/malicious'),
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
    respond = (response, url) async {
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
      respond = (response, url) async {
        switch (url.path) {
          case '/error':
            response.statusCode = 503;
          case '/redirect':
            response.statusCode = 307;
            response.headers.set('location', '$endpoint/other');
          case '/oversized':
            response.write('x' * 4097);
          default:
            response.write('{');
        }
      };
      for (final path in ['error', 'redirect', 'malformed', 'oversized']) {
        expect(
          await filter().check(sms('example.com/$path'), Verdict.safe),
          Verdict.suspicious,
        );
      }
      expect(requests, hasLength(4));
    },
  );

  test('private targets and credentials stay on the phone', () async {
    expect(
      await filter().check(
        sms(
          'https://192.168.0.1/path private.local/path '
          'https://user:secret@example.com/path',
        ),
        Verdict.safe,
      ),
      Verdict.suspicious,
    );
    expect(requests, isEmpty);
  });

  test('extra links cannot bypass the per-message request limit', () async {
    final urls = List.generate(5, (i) => 'example.com/safe?id=$i');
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
