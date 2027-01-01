import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sender_trust.dart';

void main() {
  final classifier = SenderClassifier(
    trustedSenders: ['Leumi', '*2700'],
    personalWhitelist: ['050-123 4567', 'My Clinic', 'leumi', ' '],
  );
  SenderTrust classify(String sender, {bool isContact = false}) =>
      classifier.classify(sender, isContact: isContact);

  group('SenderClassifier', () {
    test('a saved contact', () {
      expect(classify('+972529999999', isContact: true), SenderTrust.contact);
    });

    test('a bundled trusted sender', () {
      expect(classify('Leumi'), SenderTrust.trustedSender);
      expect(classify('*2700'), SenderTrust.trustedSender);
    });

    test('a sender the user added', () {
      expect(classify('0501234567'), SenderTrust.personalWhitelist);
      expect(classify('My Clinic'), SenderTrust.personalWhitelist);
    });

    test('an added number, however it was written', () {
      for (final spelling in ['(052) 765-4321', '052\u2013765\u20134321']) {
        final added = SenderClassifier(personalWhitelist: [spelling]);
        expect(
          added.classify('+972527654321', isContact: false),
          SenderTrust.personalWhitelist,
          reason: spelling,
        );
      }
    });

    test('anyone else is unknown', () {
      expect(classify('+972529999999'), SenderTrust.unknown);
      expect(classify('Leumi-Info'), SenderTrust.unknown);
      expect(classify('Leum'), SenderTrust.unknown);
    });

    test('a contact comes before both lists', () {
      expect(classify('Leumi', isContact: true), SenderTrust.contact);
      expect(classify('0501234567', isContact: true), SenderTrust.contact);
    });

    test('a blank sender is unknown, even with a blank list entry', () {
      expect(classify(''), SenderTrust.unknown);
      expect(classify(' \u200F'), SenderTrust.unknown);
    });

    test('without lists only contacts are known', () {
      final empty = SenderClassifier();
      expect(empty.classify('Leumi', isContact: false), SenderTrust.unknown);
      expect(empty.classify('Leumi', isContact: true), SenderTrust.contact);
    });
  });

  test('every level but unknown is known', () {
    final unknown = SenderTrust.values.where((trust) => !trust.isKnown);
    expect(unknown, [SenderTrust.unknown]);
  });

  group('senderKey', () {
    test('one Israeli number in every spelling', () {
      for (final spelling in [
        '0501234567',
        '050-123-4567',
        '+972501234567',
        '+972 (0)50 123 4567',
        '972501234567',
        '00972501234567',
        '\u202A+972-50-1234567\u202C',
        '(050) 123-4567',
        '(+972) 50-123-4567',
        '+(972) 50-123-4567',
        '(00972) 50-123-4567',
        '050\u2011123\u20114567',
        '050\u2013123\u20134567',
        '050\u2212123\u22124567',
        '050\u00A0123\u00A04567',
        '501234567',
        '50-123-4567',
      ]) {
        expect(senderKey(spelling), '0501234567', reason: spelling);
      }
    });

    test('a landline with its area code in brackets', () {
      expect(senderKey('(03) 123-4567'), '031234567');
      expect(senderKey('+97231234567'), '031234567');
    });

    test('other numbers stay apart', () {
      expect(senderKey('(+1) 202-555-0123'), '+12025550123');
      expect(senderKey('+12025550123'), '+12025550123');
      expect(senderKey('0012025550123'), '+12025550123');
      expect(senderKey('2025550123'), isNot(senderKey('+12025550123')));
      expect(senderKey('97255'), '97255');
      expect(senderKey('+501234567'), '+501234567');
      expect(senderKey('50123456'), '50123456');
      expect(senderKey('401234567'), '401234567');
      expect(senderKey('2700'), isNot(senderKey('*2700')));
    });

    test('names ignore case, extra spaces and invisible characters', () {
      expect(senderKey(' LEUMI\u200F '), 'leumi');
      expect(senderKey('My  Clinic'), 'my clinic');
      expect(senderKey('כללית'), 'כללית');
    });
  });
}
