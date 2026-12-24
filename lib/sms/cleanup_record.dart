import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Remembers that the setup cleanup (`existing_sms_cleanup.dart`) checked
/// every message on the phone, and with which rules. New messages are checked
/// when they arrive, so the cleanup only has work again when the rules change
/// or when another app was the default SMS app for a while.
///
/// `DefaultSmsAppReceiver.kt` counts every change of the default SMS app, and
/// the record holds that count too. A missing or damaged file only means one
/// more check.
class CleanupRecord {
  /// Creates the record on [file] and the counter [changes], for the current
  /// [rules]: the texts of the rule files that the cleanup uses.
  CleanupRecord(this.file, {required this.changes, required List<String> rules})
    : _rules = sha256
          .convert(utf8.encode(jsonEncode([_filterVersion, ...rules])))
          .toString();

  /// File name inside the app's files folder; must match the backup rules.
  static const fileName = 'cleanup_done.txt';

  /// File name of [changes] inside the app's files folder; must match
  /// `DefaultSmsAppReceiver.kt`.
  static const changesFileName = 'default_sms_app_changes';

  /// Raise this when the filter's code changes in a way that should check the
  /// messages already on the phone again. Changed rule files are noticed
  /// without it.
  static const _filterVersion = 1;

  /// Where the state of the last complete check is kept.
  final File file;

  /// Has one byte for every change of the default SMS app.
  final File changes;

  final String _rules;

  /// What a check that starts now covers: the rules, and the messages up to
  /// the last change of the default SMS app. Read it before the messages.
  Future<String> state() async {
    final count = await changes.exists() ? await changes.length() : 0;
    return '$_rules $count';
  }

  /// Whether every message was already checked in this [state].
  Future<bool> isDone(String state) async {
    try {
      return latin1.decode(await file.readAsBytes()) == state;
    } on FileSystemException {
      return false;
    }
  }

  /// Remembers that every message was checked in the [state] from before the
  /// check. If the default SMS app changed during the check, that is no longer
  /// the current state, so the next start checks again.
  Future<void> markDone(String state) => file.writeAsString(state, flush: true);
}
