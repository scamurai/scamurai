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
    // From a phone whose clock is ahead.
    expect(day(DateTime(now.year, now.month, now.day + 1)), '28.11');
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

  // Only a phone whose clocks change on that day can fail this: run it also
  // with TZ=Asia/Jerusalem, where 27 March 2026 had 23 hours.
  test('the day the clocks change is a day like any other', () {
    for (var month = 1; month <= 12; month++) {
      for (var d = 1; d <= 31; d++) {
        final today = DateTime(2026, month, d, 11);
        String day(int ago) => formatDay(
          DateTime(2026, month, d - ago, 10),
          today: 'היום',
          yesterday: 'אתמול',
          now: today,
        );
        expect(day(0), 'היום', reason: '$today');
        expect(day(1), 'אתמול', reason: '$today');
        final before = DateTime(2026, month, d - 2);
        expect(day(2), startsWith('${before.day}.${before.month}'));
      }
    }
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
    expect(sameAddress('+16505551234', '16505551234'), isTrue);
    // Abroad, with the same last digits.
    expect(sameAddress('+972500002191', '+16500002191'), isFalse);
    expect(sameAddress('0500002191', '+16500002191'), isFalse);
  });

  test('sender names match exactly, ignoring case; short codes exactly', () {
    expect(sameAddress('Clinic', 'clinic'), isTrue);
    expect(sameAddress('Clinic', 'Bank'), isFalse);
    expect(sameAddress('5555', '5555'), isTrue);
    expect(sameAddress('5555', '15555'), isFalse);
  });
}
