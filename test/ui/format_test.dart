import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/ui/format.dart';
import 'package:safesms/ui/strings.dart';

void main() {
  final now = DateTime(2026, 11, 27, 12);

  test('today shows the clock', () {
    expect(formatMessageTime(DateTime(2026, 11, 27, 9, 5), now: now), '09:05');
  });

  test('yesterday shows the word', () {
    expect(
      formatMessageTime(DateTime(2026, 11, 26, 23, 59), now: now),
      Strings.yesterday,
    );
  });

  test('earlier this year shows day.month', () {
    expect(formatMessageTime(DateTime(2026, 3, 4), now: now), '4.3');
  });

  test('another year shows day.month.yy', () {
    expect(formatMessageTime(DateTime(2025, 12, 31), now: now), '31.12.25');
  });

  test('phone numbers are detected, sender names are not', () {
    expect(isPhoneNumber('+972500000001'), isTrue);
    expect(isPhoneNumber('050-1234567'), isTrue);
    expect(isPhoneNumber('Clinic'), isFalse);
    expect(isPhoneNumber('IsraelPost'), isFalse);
  });
}
