import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Remembers that the setup cleanup (`existing_sms_cleanup.dart`) checked
/// every message on the phone, and with which rules. New messages are checked
/// when they arrive, so the cleanup only has work again when the rules change
/// or when another app was the default SMS app for a while.
///
/// `DefaultSmsAppReceiver.kt` deletes the file when the default SMS app
/// changes. A missing or damaged file only means one more check.
class CleanupRecord {
  /// Creates the record on [file] for the current [rules], the texts of the
  /// rule files that the cleanup uses.
  CleanupRecord(this.file, {required List<String> rules})
    : _rules = sha256
          .convert(utf8.encode(jsonEncode([_filterVersion, ...rules])))
          .toString();

  /// File name inside the app's files folder; must match
  /// `DefaultSmsAppReceiver.kt` and the backup rules.
  static const fileName = 'cleanup_done.txt';

  /// Raise this when the filter's code changes in a way that should check the
  /// messages already on the phone again. Changed rule files are noticed
  /// without it.
  static const _filterVersion = 1;

  /// Where the fingerprint of the rules is kept.
  final File file;

  final String _rules;

  /// Whether every message was already checked with the current rules.
  Future<bool> isDone() async {
    try {
      return latin1.decode(await file.readAsBytes()) == _rules;
    } on FileSystemException {
      return false;
    }
  }

  /// Remembers that every message was checked with the current rules.
  Future<void> markDone() => file.writeAsString(_rules, flush: true);
}
