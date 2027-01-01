import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/scam_websites.dart';

void main() {
  test('knows a listed website and its subdomains by name', () {
    final websites = ScamWebsites.fromJson('["bad.example"]');
    expect(websites.contains('bad.example'), isTrue);
    expect(websites.contains('Pay.Bad.Example.'), isTrue);
    expect(websites.contains('notbad.example'), isFalse);
    expect(websites.contains('bad.example.org'), isFalse);
  });

  final websites = ScamWebsites.fromJson('["scam.example"]');

  for (final (text, linked) in [
    ('look https://scam.example/pay?x=1', true),
    ('look scam.example', true),
    ('look HTTPS://WWW.Scam.Example.', true),
    ('good https://news.example and bad http://a.scam.example/x', true),
    ('https://notscam.example', false),
    ('https://scam.example.news.test', false),
    ('https://news.example/scam.example', false),
    ('mail me@scam.example', false),
    ('no link', false),
    ('', false),
  ]) {
    test('"$text" ${linked ? 'links' : 'does not link'} to a scam', () {
      expect(websites.isLinkedIn(text), linked);
    });
  }

  const endless = 'https://news.example:99999999999999999999999/a';
  for (final (text, linked) in [
    ('https://scam.example/pay $endless', true),
    ('$endless https://scam.example/pay', true),
    ('$endless,https://scam.example/pay', true),
    ('$endless scam.example', true),
    ('https://scam.example:99999999999999999999999/pay', true),
    ('scam.example:99999999999999999999999/pay', true),
    ('$endless https://good.example', false),
    ('$endless me@scam.example', false),
    ('https://news.example:99999999999999999999999/scam.example', false),
  ]) {
    test('"$text" with an endless port ${linked ? 'links' : 'does not link'} '
        'to a scam', () {
      expect(websites.isLinkedIn(text), linked);
    });
  }

  test('an address that cannot be read does not throw', () {
    expect(
      websites.isLinkedIn('https://news.example:99999999999999999999999/a'),
      isFalse,
    );
  });

  test('reads the bundled list', () {
    final bundled = ScamWebsites.fromJson(
      File(RulesSmsFilter.blocklistAsset).readAsStringSync(),
    );
    expect(bundled.isLinkedIn('https://il-post-delivery.example/a'), isTrue);
  });

  for (final json in ['{}', '[1]', 'x']) {
    test('refuses $json', () {
      expect(() => ScamWebsites.fromJson(json), throwsFormatException);
    });
  }
}
