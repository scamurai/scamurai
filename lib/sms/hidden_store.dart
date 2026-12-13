import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
/// The MVP has no screen for it; the leak test and a later recovery screen
/// read it with [all].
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
  Future<void> add(BlockedSms sms) async => file.writeAsString(
    '${await _seal(jsonEncode(sms.toJson()))}\n',
    mode: FileMode.append,
    flush: true,
  );

  /// Every blocked message, oldest first. A line that cannot be decrypted
  /// (damaged, or the key is gone after a restore to another phone) is
  /// skipped, so one bad line does not hide the rest.
  Future<List<BlockedSms>> all() async {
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
    final result = <BlockedSms>[];
    var next = 0;
    for (final line in lines) {
      final json = _isPlain(line)
          ? line
          : (next < opened.length ? opened[next++] : null);
      if (json == null) {
        debugPrint('SafeSMS: skipped an unreadable hidden-store line');
        continue;
      }
      result.add(BlockedSms.fromJson(jsonDecode(json) as Map<String, Object?>));
    }
    return result;
  }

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
    // Write beside the file, then swap, so a crash never leaves it half-way.
    final copy = File('${file.path}.tmp');
    await copy.writeAsString('${sealed.join('\n')}\n', flush: true);
    await copy.rename(file.path);
  }

  Future<String> _seal(String json) async => cipher == null
      ? json
      : (await cipher!.invokeMethod<String>('sealHidden', json))!;

  static bool _isPlain(String line) => line.startsWith('{');
}
