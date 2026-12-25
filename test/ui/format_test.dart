import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/ui/format.dart';

void main() {
  final now = DateTime(2026, 11, 27, 12);
  String format(DateTime time) =>
      formatMessageTime(time, yesterday: 'אתמול', now: now);

  test('today shows the clock', () {
    expect(format(DateTime(2026, 11, 27, 9, 5)), '09:05');
  });

  test('the line above a day says today, yesterday or the date', () {
    String day(DateTime time) =>
        formatDay(time, today: 'היום', yesterday: 'אתמול', now: now);
    expect(day(now), 'היום');
    expect(day(DateTime(now.year, now.month, now.day)), 'היום');
    expect(day(DateTime(now.year, now.month, now.day - 1, 23, 59)), 'אתמול');
    final older = DateTime(now.year, now.month, now.day - 2, 10);
    expect(day(older), format(older));
    expect(day(DateTime(now.year - 1, 3, 4)), '4.3.${(now.year - 1) % 100}');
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
  test('the same number written differently is the same sender', () {
    expect(sameAddress('+972501234567', '0501234567'), isTrue);
    expect(sameAddress('+972 50-123-4567', '972501234567'), isTrue);
    expect(sameAddress('0501234567', '0501234568'), isFalse);
  });

  test('sender names match exactly, ignoring case; short codes exactly', () {
    expect(sameAddress('Clinic', 'clinic'), isTrue);
    expect(sameAddress('Clinic', 'Bank'), isFalse);
    expect(sameAddress('5555', '5555'), isTrue);
    expect(sameAddress('5555', '15555'), isFalse);
  });
}
