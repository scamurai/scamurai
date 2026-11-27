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
  final day = DateTime(time.year, time.month, time.day);
  final startOfToday = DateTime(today.year, today.month, today.day);
  final daysAgo = startOfToday.difference(day).inDays;

  if (daysAgo <= 0) return formatClock(time);
  if (daysAgo == 1) return yesterday;
  if (time.year == today.year) return '${time.day}.${time.month}';
  return '${time.day}.${time.month}.${time.year % 100}';
}

/// Formats the clock time of [time] as `HH:mm`.
String formatClock(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}';
}

/// True when [address] looks like a phone number rather than a sender name,
/// so it should be laid out left-to-right inside the Hebrew UI.
bool isPhoneNumber(String address) =>
    RegExp(r'^\+?[0-9][0-9\- ]*$').hasMatch(address);
