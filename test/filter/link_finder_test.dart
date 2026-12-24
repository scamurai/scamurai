import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/link_finder.dart';

void main() {
  group('findLinkHosts', () {
    test('finds HTTP, HTTPS, www and bare links in order', () {
      expect(
        findLinkHosts(
          'http://one.example/pay https://two.example '
          'www.three.example four.example/path',
        ),
        ['one.example', 'two.example', 'www.three.example', 'four.example'],
      );
    });

    test('normalises case, trailing DNS dot and duplicate hosts', () {
      expect(
        findLinkHosts('HTTPS://BAD.EXAMPLE./pay bad.example BAD.EXAMPLE.'),
        ['bad.example'],
      );
    });

    test('handles Hebrew surroundings, punctuation, ports and bidi marks', () {
      expect(
        findLinkHosts(
          'לתשלום: (https://pay.example:8443/pay?q=1), '
          'ראו גם \u2066www.other.example\u2069!',
        ),
        ['pay.example', 'www.other.example'],
      );
    });

    test('accepts a colon as sentence punctuation around a bare link', () {
      expect(findLinkHosts('לתשלום:il-post-delivery.example/pay'), [
        'il-post-delivery.example',
      ]);
      expect(findLinkHosts('bad.example: visit now'), ['bad.example']);
    });

    test('returns the actual host rather than user information', () {
      expect(findLinkHosts('https://bad.example@safe.example/pay'), [
        'safe.example',
      ]);
    });

    test('does not treat domains in a URL path or query as hosts', () {
      expect(
        findLinkHosts(
          'https://safe.example/bad.example?next=https://evil.example',
        ),
        ['safe.example'],
      );
    });

    test('keeps nested addresses inside a bare link private', () {
      for (final separator in ['/', '?next=', '#']) {
        final body = 'www.gov.il${separator}https://other.example/x';
        expect(findLinkHosts(body), ['www.gov.il'], reason: body);
      }
    });

    test('ignores email addresses, including dotted local parts', () {
      expect(
        findLinkHosts(
          'Mail help@bad.example or first.last@other.example. '
          'Visit safe.example/help.',
        ),
        ['safe.example'],
      );
    });

    test('does not extract suffixes from malformed hosts', () {
      expect(
        findLinkHosts('-bad.example bad..evil.example bad.example123'),
        isEmpty,
      );
    });

    test('ignores unsupported schemes and plain text', () {
      expect(
        findLinkHosts('ftp://bad.example נפגשים מחר ב-10? 3.90 ש"ח'),
        isEmpty,
      );
    });

    test('finds IPv4 hosts in explicit HTTP links', () {
      expect(findLinkHosts('https://192.0.2.1/pay'), ['192.0.2.1']);
    });
  });

  group('isBlockedHost', () {
    const blocked = ['bad.example'];

    test('matches an exact host and true subdomains', () {
      expect(isBlockedHost('bad.example', blocked), isTrue);
      expect(isBlockedHost('login.bad.example', blocked), isTrue);
      expect(isBlockedHost('deep.login.bad.example', blocked), isTrue);
    });

    test('normalises entries and hosts', () {
      expect(isBlockedHost('LOGIN.BAD.EXAMPLE.', [' Bad.Example. ']), isTrue);
    });

    test('does not match domain lookalikes or suffix attacks', () {
      expect(isBlockedHost('notbad.example', blocked), isFalse);
      expect(isBlockedHost('bad.example.evil.test', blocked), isFalse);
      expect(isBlockedHost('bad-example', blocked), isFalse);
      expect(isBlockedHost('example', blocked), isFalse);
    });

    test('an empty list or empty entry blocks nothing', () {
      expect(isBlockedHost('safe.example', []), isFalse);
      expect(isBlockedHost('safe.example', ['']), isFalse);
    });
  });
}
