import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// How the user chose to be protected.
enum ProtectionMode {
  /// "Only people I know": only senders the user knows or trusts reach the
  /// inbox.
  strict,

  /// "Filter for me": every message reaches the inbox unless the filter
  /// hides it.
  filter,
}

/// Remembers the chosen [ProtectionMode] in a small file inside the app's
/// own folder, next to the hidden store. The screens and the background
/// engine that decides incoming SMS run separately, so the file is read each
/// time instead of being kept in memory.
class ProtectionModeStore {
  /// Creates the store on [file].
  const ProtectionModeStore(this.file);

  /// File name inside the app's files folder.
  static const fileName = 'protection_mode.json';

  /// Where the choice is kept.
  final File file;

  /// The chosen mode, or null when the user has not chosen yet. A damaged
  /// file also gives null, so the user is asked again instead of getting a
  /// mode they did not choose.
  Future<ProtectionMode?> read() async {
    try {
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      final name = json is Map<String, Object?> ? json['mode'] : null;
      return ProtectionMode.values.asNameMap()[name];
    } on Exception catch (e) {
      debugPrint('SafeSMS: reading the protection mode failed: $e');
      return null;
    }
  }

  /// Stores [mode]. The new file replaces the old one in one step, so an
  /// SMS that arrives meanwhile sees the old choice or the new one. Throws
  /// when it cannot be saved; the old choice then stays.
  ///
  /// Saves to the same file run one after the other, so after two quick taps
  /// the last choice is the one that stays.
  Future<void> write(ProtectionMode mode) {
    final previous = _lastSaves[file.path] ?? Future<void>.value();
    final save = previous.then((_) => _save(mode));
    // The caller gets the error of its own save; the next save still runs.
    _lastSaves[file.path] = save.then((_) {}, onError: (Object _) {});
    return save;
  }

  /// The last save of each file, finished or not. Shared by all stores, since
  /// two screens may each create their own.
  static final _lastSaves = <String, Future<void>>{};

  Future<void> _save(ProtectionMode mode) async {
    await file.parent.create(recursive: true);
    final draft = File('${file.path}.tmp');
    await draft.writeAsString(jsonEncode({'mode': mode.name}), flush: true);
    await draft.rename(file.path);
  }
}
