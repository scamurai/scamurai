import 'dart:convert';
import 'dart:io';

/// A message the filter blocked. Never shown, never notified, never in the
/// phone's SMS store.
class BlockedSms {
  /// Creates a blocked message record.
  const BlockedSms({
    required this.sender,
    required this.body,
    required this.timestamp,
    required this.verdict,
  });

  /// Builds a record from one line of the hidden store.
  factory BlockedSms.fromJson(Map<String, Object?> json) => BlockedSms(
    sender: json['sender'] as String? ?? '',
    body: json['body'] as String? ?? '',
    timestamp: DateTime.fromMillisecondsSinceEpoch(
      (json['timestamp'] as num?)?.toInt() ?? 0,
    ),
    verdict: json['verdict'] as String? ?? 'unknown',
  );

  /// Phone number or sender ID.
  final String sender;

  /// Full message text.
  final String body;

  /// When it was received.
  final DateTime timestamp;

  /// `malicious`, `suspicious`, `error`/`timeout` when native code had to
  /// hide it without a decision, or `save_failed` for a safe message the
  /// phone's SMS store refused (not a scam).
  final String verdict;

  /// One line of the hidden store.
  Map<String, Object?> toJson() => {
    'sender': sender,
    'body': body,
    'timestamp': timestamp.millisecondsSinceEpoch,
    'verdict': verdict,
  };
}

/// SafeSMS's private store for blocked messages: one JSON object per line in
/// a file inside the app's own folder (`blocked_sms.jsonl`). The native
/// fallback in `SmsBackgroundEngine.kt` writes the same format.
///
/// The MVP has no screen for it; the leak test and a later recovery screen
/// read it with [all].
class HiddenStore {
  /// Creates the store on [file].
  HiddenStore(this.file);

  /// File name inside the app's files folder.
  static const fileName = 'blocked_sms.jsonl';

  /// Where the records live.
  final File file;

  /// Appends [sms].
  Future<void> add(BlockedSms sms) => file.writeAsString(
    '${jsonEncode(sms.toJson())}\n',
    mode: FileMode.append,
    flush: true,
  );

  /// Every blocked message, oldest first.
  Future<List<BlockedSms>> all() async {
    if (!await file.exists()) return [];
    final lines = await file.readAsLines();
    return [
      for (final line in lines)
        if (line.trim().isNotEmpty)
          BlockedSms.fromJson(jsonDecode(line) as Map<String, Object?>),
    ];
  }
}
