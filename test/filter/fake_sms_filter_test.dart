import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/fake_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';

Sms _sms(String body) => Sms(
  sender: '+972500000000',
  body: body,
  timestamp: DateTime(2026, 11, 26),
  isContact: false,
);

void main() {
  const filter = FakeSmsFilter();

  test('body containing SCAM is malicious', () {
    expect(filter.decide(_sms('this is a SCAM')), Verdict.malicious);
  });

  test('anything else is safe', () {
    expect(filter.decide(_sms('נפגשים מחר ב-10?')), Verdict.safe);
  });
}
