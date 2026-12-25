import '../filter/sender_trust.dart';

/// Formats [time] for a message list: `HH:mm` today, the word [yesterday]
/// for yesterday, otherwise `d.M` (or `d.M.yy` in another year).
///
/// [now] is for tests; it defaults to the current time.
String formatMessageTime(
  DateTime time, {
  required String yesterday,
  DateTime? now,
}) {
  final today = now ?? DateTime.now();
  // In UTC every day has 24 hours, also when the clocks change here.
  final day = DateTime.utc(time.year, time.month, time.day);
  final daysAgo = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(day).inDays;

  if (daysAgo <= 0) return formatClock(time);
  if (daysAgo == 1) return yesterday;
  if (time.year == today.year) return '${time.day}.${time.month}';
  return '${time.day}.${time.month}.${time.year % 100}';
}

/// Formats the day of [time] for the line above a day's messages: the words
/// [today] and [yesterday], otherwise the date as in [formatMessageTime].
String formatDay(
  DateTime time, {
  required String today,
  required String yesterday,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  if (isSameDay(time, current)) return today;
  // A message can come from a phone whose clock is ahead.
  if (time.isAfter(current)) return '${time.day}.${time.month}';
  return formatMessageTime(time, yesterday: yesterday, now: current);
}

/// Whether [a] and [b] are on the same day.
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Formats the clock time of [time] as `HH:mm`.
String formatClock(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}';
}

/// True when [address] looks like a phone number rather than a sender name,
/// so it should be laid out left-to-right inside the Hebrew UI.
bool isPhoneNumber(String address) =>
    RegExp(r'^\+?[0-9][0-9\- ]*$').hasMatch(address);

/// True when [a] and [b] are the same sender, even if the phone wrote the
/// number differently: `+972 50-123-4567`, `0501234567` and `972501234567`
/// all match (see [senderKey]). The whole number counts: one abroad can end
/// with the same digits. Sender names such as `Clinic` must match exactly,
/// ignoring case.
bool sameAddress(String a, String b) {
  if (senderKey(a) == senderKey(b)) return true;
  if (!isPhoneNumber(a) || !isPhoneNumber(b)) return false;
  // A number abroad, written with and without its plus.
  final notDigit = RegExp(r'\D');
  return a.replaceAll(notDigit, '') == b.replaceAll(notDigit, '');
}
