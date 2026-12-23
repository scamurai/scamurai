import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Remembers which delivered messages passed every link check, for the
/// "Checked" label. The phone's SMS store has no place for it.
///
/// The background engine adds messages and the screens read them, like the
/// trusted list. The file has one line for each message, a hash: neither the
/// text nor the sender can be read from it. A message without a line shows
/// "Unknown sender", so losing the file never makes a message look safer.
class CheckedMessages {
  /// Creates the store on [file].
  const CheckedMessages(this.file);

  /// File name inside the app's files folder.
  static const fileName = 'checked_messages.txt';

  /// Where the hashes are kept.
  final File file;

  /// What identifies a message: its sender, time and whole text. The id of
  /// the SMS store does not, since Android can give it to a later message.
  static String keyOf({
    required String sender,
    required String body,
    required DateTime timestamp,
  }) => sha256
      .convert(
        utf8.encode(
          jsonEncode([sender, timestamp.millisecondsSinceEpoch, body]),
        ),
      )
      .toString();

  /// Remembers that this message passed the checks.
  Future<void> add({
    required String sender,
    required String body,
    required DateTime timestamp,
  }) async {
    final key = keyOf(sender: sender, body: body, timestamp: timestamp);
    await file.parent.create(recursive: true);
    // The line break comes first as well, so that a line that was cut off
    // (the phone went off) does not spoil this one.
    await file.writeAsString('\n$key\n', mode: FileMode.append, flush: true);
  }

  /// The keys of every remembered message.
  Future<Set<String>> read() async {
    if (!await file.exists()) return const {};
    final lines = latin1.decode(await file.readAsBytes()).split('\n');
    return {...lines.where(_key.hasMatch)};
  }

  static final _key = RegExp(r'^[0-9a-f]{64}$');
}
