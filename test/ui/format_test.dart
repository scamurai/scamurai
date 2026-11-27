import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/ui/format.dart';

void main() {
  final now = DateTime(2026, 11, 27, 12);
  String format(DateTime time) =>
      formatMessageTime(time, yesterday: 'אתמול', now: now);

  test('today shows the clock', () {
    expect(format(DateTime(2026, 11, 27, 9, 5)), '09:05');
  });

  test('yesterday shows the word', () {
    expect(format(DateTime(2026, 11, 26, 23, 59)), 'אתמול');
  });

  test('earlier this year shows day.month', () {
    expect(format(DateTime(2026, 3, 4)), '4.3');
  });

  test('another year shows day.month.yy', () {
    expect(format(DateTime(2025, 12, 31)), '31.12.25');
  });

  test('phone numbers are detected, sender names are not', () {
    expect(isPhoneNumber('+972500000001'), isTrue);
    expect(isPhoneNumber('050-1234567'), isTrue);
    expect(isPhoneNumber('Clinic'), isFalse);
    expect(isPhoneNumber('IsraelPost'), isFalse);
  });
}
