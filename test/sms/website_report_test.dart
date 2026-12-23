import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/website_report.dart';

/// A server on this computer that keeps every byte it receives.
class _Server {
  _Server(this._socket, this._status) {
    _socket.listen((client) {
      final request = StringBuffer();
      requests.add(request);
      client.listen((bytes) {
        request.write(latin1.decode(bytes));
        final text = '$request';
        final end = text.indexOf('\r\n\r\n');
        if (end < 0 || !text.contains('}', end)) return;
        client.write(
          'HTTP/1.1 $_status X\r\nContent-Length: 0\r\nConnection: close\r\n\r\n',
        );
        unawaited(client.close());
      });
    });
  }

  static Future<_Server> start({int status = 200}) async =>
      _Server(await ServerSocket.bind('127.0.0.1', 0), status);

  final ServerSocket _socket;
  final int _status;
  final requests = <StringBuffer>[];

  String get address => 'http://127.0.0.1:${_socket.port}';

  Future<void> stop() => _socket.close();
}

void main() {
  group('reportableWebsites', () {
    test('finds only the website names', () {
      expect(
        reportableWebsites(
          'לחץ https://Pay.Example.com:8443/id/0501234567?name=dana#x '
          'או www.second.example/abc ושוב pay.example.com',
        ),
        ['pay.example.com', 'www.second.example'],
      );
      expect(reportableWebsites('a.example,https://b.example/x'), [
        'a.example',
        'b.example',
      ]);
      expect(reportableWebsites('לחץ/י:example.com/a'), ['example.com']);
    });

    test('never takes a part of a path or an email for a website', () {
      for (final link in [
        'https://example.com/a,john.smith',
        'https://example.com/a(john.smith)',
        'https://example.com?a=1;john.smith',
        'https://example.com#x,john.smith',
        'example.com/a,john.smith',
        'לחץ/י:example.com/a,john.smith',
        'https://john.smith@example.com/a',
        'john.smith@mail.example example.com',
      ]) {
        expect(reportableWebsites(link), ['example.com'], reason: link);
      }
    });

    test('sends nothing from an email or an unreadable link', () {
      for (final text in [
        'dana.cohen#work@example.com',
        'mailto:dana.cohen#work@example.com',
        'dana.cohen/work@example.com',
        "o'dana.cohen@example.com",
        '"dana.cohen"@example.com',
        'dana.cohen@пример.рф',
        'https://[::1]/?a=priv.example.com',
        'https://[::1]/docs,dana.cohen',
        '[::1]/docs,dana.cohen',
        'https://dana.cohen,x@example.com/',
        'пример.рф/?mail=john.smith.com',
        'https://пример.рф/?mail=john.smith.com',
        'https://пример.рф/?next=https://private.example',
        'http://192.168.1.1/a,john.smith',
        'router/?mail=john.smith.com',
        'router?next=https://private.example',
        'נתב?name=dana.cohen',
        'موجه?name=dana.cohen',
        'נתב/docs,dana.cohen',
        'נתב/docs:dana.cohen',
        'נתב#dana.cohen',
        '"dana.cohen work"@example.com',
        r'"dana.cohen \"at\" work"@example.com',
        'dana.cohen (at work)@example.com',
        'dana.cohen(work)@example.com',
        'dana.cohen#work@[192.0.2.1]',
        'dana.cohen#work@[IPv6:2001:db8::1]',
        'dana.cohen#work@localhost',
        'dana.cohen @ example.com',
        'dana.cohen＠example.com',
        'dana.cohen%40example.com',
        'name=dana.cohen',
        'someapp://open/?mail=john.smith.com',
      ]) {
        expect(reportableWebsites(text), isEmpty, reason: text);
      }
    });

    test('still finds the real link beside them', () {
      for (final text in [
        'dana.cohen#work@example.org https://bad.example/a',
        'https://[::1]/docs,dana.cohen bad.example/a',
        'intent://open/?url=https://bad.example/a,john.smith',
        'לחצו כאן:https://bad.example/a',
        'ב-https://bad.example/a',
        '(https://bad.example)',
        'bad.example:8080/a,john.smith',
        'bad.example.',
        'https://bad.example/?mail=dana.cohen@example.org',
        r'https://bad.example\john.smith',
      ]) {
        expect(reportableWebsites(text), ['bad.example'], reason: text);
      }
      expect(reportableWebsites('https://a.example,b.example/x'), [
        'a.example',
        'b.example',
      ]);
    });

    test('leaves out what the server refuses', () {
      expect(reportableWebsites('שלום, נתראה מחר ב-10:30'), isEmpty);
      expect(reportableWebsites('http://192.168.1.1/a'), isEmpty);
      expect(reportableWebsites('http://router.local/a'), isEmpty);
      expect(reportableWebsites('https://пример.рф/a'), isEmpty);
    });
  });

  test('a separate link is found beside every kind of email', () {
    for (final email in [
      '"dana.cohen work"@example.com',
      'dana.cohen#work@[192.0.2.1]',
      'dana.cohen (at work)@example.com',
      'dana.cohen @ example.com',
    ]) {
      expect(reportableWebsites('$email https://ok.example/path'), [
        'ok.example',
      ], reason: email);
      expect(reportableWebsites('https://ok.example/path $email'), [
        'ok.example',
      ], reason: email);
    }
  });

  test('an email in the path or query does not hide a www website', () {
    for (final link in [
      'www.example.com/pay?email=dana.cohen@example.org',
      'www.example.com?email=dana.cohen@example.org',
      'www.example.com/pay?email=dana.cohen%40example.org',
      'www.example.com/@dana.cohen',
      'ב-www.example.com/@dana.cohen',
      'www.example.com:443/@dana.cohen',
    ]) {
      expect(reportableWebsites(link), ['www.example.com'], reason: link);
    }
    for (final email in [
      'www.dana.cohen@example.com',
      'www.dana.cohen#work@example.com',
      'dana.cohen/www.dana.cohen@example.com',
      'dana.cohen/work@example.com',
    ]) {
      expect(reportableWebsites(email), isEmpty, reason: email);
    }
  });

  test('a mailto link is an address as a whole', () {
    for (final link in [
      'mailto:www.dana.cohen/work@example.org',
      'MailTo:www.dana.cohen/work@example.org',
      'mailto: www.dana.cohen/work@example.org',
      'ל-mailto:www.dana.cohen/work@example.org',
      '<mailto:www.dana.cohen?x@example.org>',
      'mailto:"www.dana.cohen/ work"@example.org',
      'sip:www.dana.cohen/work@example.org',
    ]) {
      expect(reportableWebsites(link), isEmpty, reason: link);
      expect(reportableWebsites('$link www.example.com/a'), [
        'www.example.com',
      ], reason: link);
      expect(reportableWebsites('www.example.com/a@b $link'), [
        'www.example.com',
      ], reason: link);
    }
  });

  test('a link with an impossible port does not throw', () {
    const link = 'https://example.org:11111111111111111111111/x,dana.cohen';
    expect(reportableWebsites(link), ['example.org']);
    expect(reportableWebsites('example.org:111111111111111111111/x'), [
      'example.org',
    ]);
  });

  group('WebsiteReporter', () {
    test('no text, sender or link path leaves the phone', () async {
      final server = await _Server.start();
      addTearDown(server.stop);
      const body =
          'Dear Dana, code 4711. Pay at '
          'https://user:secret@Pay.Example.com:8443/id/0501234567,john.smith'
          '?name=dana#part or call +972500000888';

      await WebsiteReporter(
        server.address,
        allowLoopbackHttp: true,
      ).send(reportableWebsites(body));

      // All that was sent, byte for byte, apart from the Dart version.
      final port = Uri.parse(server.address).port;
      final [request] = server.requests;
      expect(
        '$request'.replaceFirst(RegExp(r'Dart/\S+ \(dart:io\)'), 'Dart'),
        allOf(
          startsWith('POST /report HTTP/1.1\r\n'),
          endsWith('{"hostname":"pay.example.com"}\r\n0\r\n\r\n'),
        ),
      );
      final headers = [
        for (final line in '$request'.split('\r\n\r\n').first.split('\r\n'))
          line.split(':').first.toLowerCase(),
      ]..removeAt(0);
      expect(headers.toSet(), {
        'user-agent',
        'content-type',
        'accept-encoding',
        'transfer-encoding',
        'host',
      });
      expect('$request', contains('host: 127.0.0.1:$port'));
      for (final private in [
        'Dana', 'dana', '4711', 'secret', '8443', '0501234567', 'john', //
        'name=', 'part', '972500000888',
      ]) {
        expect('$request', isNot(contains(private)));
      }
    });

    test('sends every website by itself', () async {
      final server = await _Server.start();
      addTearDown(server.stop);
      await WebsiteReporter(
        server.address,
        allowLoopbackHttp: true,
      ).send(['a.example', 'b.example']);
      expect(server.requests, hasLength(2));
    });

    test('fails when the server does not confirm', () async {
      final server = await _Server.start(status: 429);
      addTearDown(server.stop);
      final reporter = WebsiteReporter(server.address, allowLoopbackHttp: true);
      await expectLater(
        reporter.send(['a.example']),
        throwsA(isA<HttpException>()),
      );
    });

    test('sends nothing without a safe server address', () async {
      final server = await _Server.start();
      addTearDown(server.stop);
      for (final address in ['', 'not an address', server.address]) {
        await expectLater(
          WebsiteReporter(address).send(['a.example']),
          throwsStateError,
        );
      }
      expect(server.requests, isEmpty);
    });
  });
}
