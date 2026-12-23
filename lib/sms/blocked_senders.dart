import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../filter/sender_trust.dart';
import '../filter/sms_filter.dart';

/// Keeps the senders the user blocked in a small file inside the app's own
/// folder. They never leave the phone. Like the trusted senders, the file is
/// read again for every use, because the screens and the background engine
/// run separately.
class BlockedSendersStore {
  /// Creates the store on [file].
  const BlockedSendersStore(this.file);

  /// File name inside the app's files folder.
  static const fileName = 'blocked_senders.json';

  /// Where the senders are kept.
  final File file;

  /// The [senderKey] of every blocked sender; empty when there are none or
  /// the file is damaged. Synchronous, because [SmsFilter.decide] is.
  /// Throws a [FileSystemException] when the phone cannot read the file.
  Set<String> read() {
    if (!file.existsSync()) return {};
    final bytes = file.readAsBytesSync();
    try {
      final json = jsonDecode(utf8.decode(bytes));
      return json is List ? {...json.whereType<String>()} : {};
    } on FormatException {
      return {};
    }
  }

  /// Blocks [sender], in any spelling.
  void block(String sender) => _write(read()..add(senderKey(sender)));

  /// Stops blocking [sender], in any spelling.
  void unblock(String sender) => _write(read()..remove(senderKey(sender)));

  /// Writes beside the file, then swaps, so an SMS that arrives meanwhile
  /// sees the old list or the new one.
  void _write(Set<String> keys) {
    file.parent.createSync(recursive: true);
    File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode([...keys]), flush: true)
      ..renameSync(file.path);
  }
}

/// Hides every new message of a sender the user blocked, also of a contact,
/// and leaves all others to [inner].
class BlockedSendersFilter implements SmsFilter {
  /// Creates the filter in front of [inner].
  const BlockedSendersFilter(this.inner, this.store);

  /// Decides about everyone who is not blocked.
  final SmsFilter inner;

  /// The blocked senders.
  final BlockedSendersStore store;

  @override
  Verdict decide(Sms sms) {
    try {
      if (store.read().contains(senderKey(sms.sender))) {
        return Verdict.malicious;
      }
    } on FileSystemException catch (e) {
      // The other checks still run; the message must not get lost.
      debugPrint('SafeSMS: reading the blocked senders failed: $e');
    }
    return inner.decide(sms);
  }
}
