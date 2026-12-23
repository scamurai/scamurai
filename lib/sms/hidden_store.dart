import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A message the filter blocked. Shown only in the spam folder, never
/// notified, never in the phone's SMS store.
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

/// SafeSMS's private store for blocked messages: one record per line in a
/// file inside the app's own folder (`blocked_sms.jsonl`). The native
/// fallback in `SmsBackgroundEngine.kt` writes the same format.
///
/// On the phone every line is encrypted (HLD §2.4): the JSON record is sealed
/// with an AES-256-GCM key that stays in the Android Keystore
/// (`HiddenStoreCipher.kt`), so the file is unreadable outside the app.
/// A sealed line is base64 and never starts with `{`; a line that does is a
/// plain record from an older version, still read, and sealed by
/// [sealPlainLines].
///
/// The spam folder reads it through `HiddenMessages`, and the leak test with
/// [all].
class HiddenStore {
  /// Creates the store on [file]. [cipher] is the channel whose `sealHidden`
  /// and `openHidden` methods encrypt and decrypt lines (the background
  /// engine's); without it records are stored plain (tests, off the phone).
  HiddenStore(this.file, {this.cipher});

  /// File name inside the app's files folder.
  static const fileName = 'blocked_sms.jsonl';

  /// Where the records live.
  final File file;

  /// Encrypts and decrypts the lines, or null to store them plain.
  final MethodChannel? cipher;

  /// Appends [sms], encrypted when there is a [cipher]. Throws if it cannot
  /// be encrypted; the native side then keeps the message (fail closed).
  /// [now] (default: the current time) is kept as the time it was hidden.
  Future<void> add(BlockedSms sms, {DateTime? now}) async => file.writeAsString(
    '${await _seal(_withHiddenAt(sms.toJson(), now ?? DateTime.now()))}\n',
    mode: FileMode.append,
    flush: true,
  );

  /// Every blocked message, oldest first. A line that cannot be decrypted
  /// (damaged, or the key is gone after a restore to another phone) is
  /// skipped, so one bad line does not hide the rest.
  Future<List<BlockedSms>> all() async => [
    for (final (_, json) in await _read())
      if (json != null)
        BlockedSms.fromJson(jsonDecode(json) as Map<String, Object?>),
  ];

  /// Removes the first record equal to [sms] and says whether there was one.
  /// Used when a message the native timeout hid turns out to be safe.
  ///
  /// The file is rewritten, so a record appended at that very moment (a few
  /// milliseconds) could be lost; if that ever matters, give the file one
  /// writer.
  Future<bool> remove(BlockedSms sms) async {
    final entries = await _read();
    final index = entries.indexWhere((entry) {
      if (entry.$2 == null) return false;
      final found = BlockedSms.fromJson(
        jsonDecode(entry.$2!) as Map<String, Object?>,
      );
      return found.sender == sms.sender &&
          found.body == sms.body &&
          found.timestamp == sms.timestamp &&
          found.verdict == sms.verdict;
    });
    if (index < 0) return false;
    entries.removeAt(index);
    await _replace([for (final (line, _) in entries) line]);
    return true;
  }

  /// Every stored line with its decrypted JSON; null when it is unreadable.
  Future<List<(String, String?)>> _read() async {
    if (!await file.exists()) return [];
    final lines = [
      for (final line in await file.readAsLines())
        if (line.trim().isNotEmpty) line,
    ];
    final sealed = [
      for (final line in lines)
        if (!_isPlain(line)) line,
    ];
    final opened = sealed.isEmpty || cipher == null
        ? const <String?>[]
        : await cipher!.invokeListMethod<String?>('openHidden', sealed) ??
              const <String?>[];
    final result = <(String, String?)>[];
    var next = 0;
    for (final line in lines) {
      final json = _isPlain(line)
          ? line
          : (next < opened.length ? opened[next++] : null);
      if (json == null) {
        debugPrint('SafeSMS: skipped an unreadable hidden-store line');
      }
      result.add((line, json));
    }
    return result;
  }

  /// Deletes every record hidden more than [retention] before [now]
  /// (default: the current time) and returns how many were deleted (HLD
  /// §2.4). It counts from when the message was hidden, not received, because
  /// the setup cleanup also hides messages that are already old. Records
  /// written by the native fallback in `SmsBackgroundEngine.kt` are in the
  /// same file and format, so they are deleted the same way.
  ///
  /// A record from an older version does not say when it was hidden. It gets
  /// [now] as that time, so the user still has the full [retention] to find it.
  ///
  /// A line that cannot be decrypted has no readable date, so it is kept.
  /// The file is rewritten only when something changed; see [remove] for
  /// the risk that carries.
  Future<int> purgeExpired({DateTime? now}) async {
    final time = now ?? DateTime.now();
    final cutoff = time.subtract(retention).millisecondsSinceEpoch;
    final kept = <String>[];
    var deleted = 0;
    var dated = 0;
    for (final (line, json) in await _read()) {
      if (json == null) {
        kept.add(line);
        continue;
      }
      final record = jsonDecode(json) as Map<String, Object?>;
      final hiddenAt = record[_hiddenAtKey] as num?;
      if (hiddenAt == null) {
        kept.add(await _seal(_withHiddenAt(record, time)));
        dated++;
      } else if (hiddenAt < cutoff) {
        deleted++;
      } else {
        kept.add(line);
      }
    }
    if (deleted + dated > 0) await _replace(kept);
    return deleted;
  }

  /// How long a blocked message is kept after it was hidden.
  static const retention = Duration(days: 30);

  /// When a record was hidden, in its JSON; must match
  /// `SmsBackgroundEngine.kt`.
  static const _hiddenAtKey = 'hiddenAt';

  static String _withHiddenAt(Map<String, Object?> record, DateTime time) =>
      jsonEncode({...record, _hiddenAtKey: time.millisecondsSinceEpoch});

  /// Encrypts the plain lines an older version (or the native fallback when
  /// the Keystore failed) left in the file. Does nothing when there are none.
  Future<void> sealPlainLines() async {
    if (cipher == null || !await file.exists()) return;
    final lines = await file.readAsLines();
    if (!lines.any(_isPlain)) return;
    final sealed = [
      for (final line in lines)
        if (line.trim().isNotEmpty) _isPlain(line) ? await _seal(line) : line,
    ];
    await _replace(sealed);
  }

  /// Writes beside the file, then swaps, so a crash never leaves it half-way.
  Future<void> _replace(List<String> lines) async {
    final copy = File('${file.path}.tmp');
    await copy.writeAsString(lines.map((l) => '$l\n').join(), flush: true);
    await copy.rename(file.path);
  }

  Future<String> _seal(String json) async => cipher == null
      ? json
      : (await cipher!.invokeMethod<String>('sealHidden', json))!;

  static bool _isPlain(String line) => line.startsWith('{');
}
