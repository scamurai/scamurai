import 'dart:async';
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
    this.mms,
    this.hasFiles = false,
  });

  /// Builds a record from one line of the hidden store.
  factory BlockedSms.fromJson(Map<String, Object?> json) => BlockedSms(
    sender: json['sender'] as String? ?? '',
    body: json['body'] as String? ?? '',
    timestamp: DateTime.fromMillisecondsSinceEpoch(
      (json['timestamp'] as num?)?.toInt() ?? 0,
    ),
    verdict: json['verdict'] as String? ?? 'unknown',
    mms: json['mms'] as String?,
    hasFiles: json['files'] as bool? ?? false,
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

  /// For a picture message, its id for [HiddenStore.readMms]; null for an SMS.
  final String? mms;

  /// Whether that message has pictures or other files.
  final bool hasFiles;

  /// Whether nobody decided yet if this is a scam.
  bool get isUndecided => verdict == 'timeout' || verdict == 'error';

  /// Whether [other] is the same message, whatever its verdict. A picture
  /// message is known by its id: two without text can be equal.
  bool isSameMessage(BlockedSms other) => mms != null || other.mms != null
      ? mms == other.mms
      : sender == other.sender &&
            body == other.body &&
            timestamp == other.timestamp;

  /// One line of the hidden store.
  Map<String, Object?> toJson() => {
    'sender': sender,
    'body': body,
    'timestamp': timestamp.millisecondsSinceEpoch,
    'verdict': verdict,
    'mms': ?mms,
    if (hasFiles) 'files': true,
  };
}

/// SafeSMS's private store for blocked messages: one record per line in a
/// file inside the app's own folder (`blocked_sms.jsonl`). Only this class
/// writes that file. The native fallback in `SmsBackgroundEngine.kt` puts each
/// message it hides in a file of its own in [fallbackFolder], and the store
/// moves them into [file] before it reads or changes it.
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

  /// Folder beside [file] with the messages the native fallback hid; must
  /// match `SmsBackgroundEngine.kt`.
  static const fallbackFolder = 'blocked_sms_fallback';

  /// Ending of a complete file in [fallbackFolder].
  static const fallbackEnding = '.line';

  /// Where the records live.
  final File file;

  /// Encrypts and decrypts the lines, or null to store them plain.
  final MethodChannel? cipher;

  /// Appends [sms], encrypted when there is a [cipher]. Throws if it cannot
  /// be encrypted; the native side then keeps the message (fail closed).
  /// [now] (default: the current time) is kept as the time it was hidden.
  ///
  /// [pdu] is the whole picture message when [sms] is one. It is written
  /// first, so there is never a record without its pictures.
  Future<void> add(BlockedSms sms, {DateTime? now, Uint8List? pdu}) => _inTurn(
    () async {
      final id = sms.mms;
      if (id != null && pdu != null) await _writeMms(id, pdu);
      await file.writeAsString(
        '${await _seal(_withHiddenAt(sms.toJson(), now ?? DateTime.now()))}\n',
        mode: FileMode.append,
        flush: true,
      );
    },
  );

  /// Every blocked message, oldest first. A line that cannot be decrypted
  /// (damaged, or the key is gone after a restore to another phone) is
  /// skipped, so one bad line does not hide the rest.
  Future<List<BlockedSms>> all() async {
    await _openAhead();
    return _inTurn(_all);
  }

  Future<List<BlockedSms>> _all() async => [
    for (final (_, json) in await _read())
      if (json != null)
        BlockedSms.fromJson(jsonDecode(json) as Map<String, Object?>),
  ];

  /// Removes the first record equal to [sms] and says whether there was one.
  /// Used when a message the native timeout hid turns out to be safe, and
  /// when the user releases one.
  Future<bool> remove(BlockedSms sms) => _change((records) {
    final index = _indexOf(records, sms);
    if (index < 0) return false;
    records.removeAt(index);
    return true;
  });

  /// Removes every record of the message [sms], whatever its verdict.
  Future<bool> removeMessage(BlockedSms sms) => _change((records) {
    final before = records.length;
    records.removeWhere((entry) => entry.$2?.isSameMessage(sms) ?? false);
    return records.length < before;
  });

  /// Gives the undecided record [sms] its real [verdict]. Says false when it
  /// is not there any more.
  Future<bool> decide(BlockedSms sms, String verdict) async {
    if (await removeIfDecided(sms)) return true;
    return _change((records) async {
      final index = _indexOf(records, sms);
      if (index < 0) return false;
      final record =
          jsonDecode(_opened[records[index].$1] ?? records[index].$1)
              as Map<String, Object?>;
      final decided = {...record, 'verdict': verdict};
      records[index] = (await _seal(jsonEncode(decided)), null);
      return true;
    });
  }

  /// Removes the undecided record [sms] if there is another record of the
  /// same message with a verdict, and says whether it did.
  Future<bool> removeIfDecided(BlockedSms sms) => _change((records) {
    final index = _indexOf(records, sms);
    final decided = records.any(
      (entry) =>
          entry.$2 != null &&
          !entry.$2!.isUndecided &&
          entry.$2!.isSameMessage(sms),
    );
    if (index < 0 || !decided) return false;
    records.removeAt(index);
    return true;
  });

  /// Whether there is a record equal to [sms].
  Future<bool> contains(BlockedSms sms) async => (await all()).any(
    (found) => found.isSameMessage(sms) && found.verdict == sms.verdict,
  );

  /// Whether the message [sms] is hidden, whatever the verdict.
  Future<bool> containsMessage(BlockedSms sms) async =>
      (await all()).any(sms.isSameMessage);

  /// The undecided messages that were hidden before [before]. A record from
  /// an older version, which does not say when, is one of them. One that
  /// [purgeExpired] would delete [now] (default: the current time) is not.
  Future<List<BlockedSms>> undecided({
    required DateTime before,
    DateTime? now,
  }) async {
    final cutoff = _cutoff(now ?? DateTime.now());
    await _openAhead();
    return _inTurn(() async {
      final found = <BlockedSms>[];
      for (final (_, json) in await _read()) {
        if (json == null) continue;
        final record = jsonDecode(json) as Map<String, Object?>;
        final sms = BlockedSms.fromJson(record);
        final hiddenAt = record[_hiddenAtKey] as num?;
        final isCandidate =
            hiddenAt == null ||
            hiddenAt >= cutoff && hiddenAt < before.millisecondsSinceEpoch;
        if (sms.isUndecided && isCandidate) found.add(sms);
      }
      return found;
    });
  }

  static int _indexOf(List<(String, BlockedSms?)> records, BlockedSms sms) =>
      records.indexWhere(
        (entry) =>
            (entry.$2?.isSameMessage(sms) ?? false) &&
            entry.$2!.verdict == sms.verdict,
      );

  /// Lets [change] edit the lines with their records (null when unreadable),
  /// and writes them if it says true. A picture message whose record is gone
  /// is deleted as well.
  Future<bool> _change(
    FutureOr<bool> Function(List<(String, BlockedSms?)> records) change,
  ) async {
    await _openAhead();
    return _inTurn(() async {
      final records = [
        for (final (line, json) in await _read())
          (
            line,
            json == null
                ? null
                : BlockedSms.fromJson(jsonDecode(json) as Map<String, Object?>),
          ),
      ];
      final before = [for (final (_, sms) in records) ?sms?.mms];
      if (!await change(records)) return false;
      await _replace([for (final (line, _) in records) line]);
      for (final id in before) {
        if (!records.any((entry) => entry.$2?.mms == id)) await _deleteMms(id);
      }
      return true;
    });
  }

  /// Every stored line with its decrypted JSON; null when it is unreadable.
  Future<List<(String, String?)>> _read() async {
    final lines = await _lines();
    // Forget the lines that are gone.
    final stored = lines.toSet();
    _opened.removeWhere((line, _) => !stored.contains(line));
    _unreadable.removeWhere((line) => !stored.contains(line));
    // Only the few that arrived after [_openAhead]. It tried the unreadable
    // ones already, and there may be many.
    await _open([
      for (final line in _unopened(lines))
        if (!_unreadable.contains(line)) line,
    ]);
    final result = <(String, String?)>[];
    for (final line in lines) {
      final json = _isPlain(line) ? line : _opened[line];
      if (json == null) {
        debugPrint('SafeSMS: skipped an unreadable hidden-store line');
      }
      result.add((line, json));
    }
    return result;
  }

  Future<List<String>> _lines() async {
    await _takeFallback();
    if (!await file.exists()) return [];
    return [
      for (final line in await file.readAsLines())
        if (line.trim().isNotEmpty) line,
    ];
  }

  /// The decrypted JSON of the sealed lines, in memory only. Decrypting
  /// takes over a millisecond for each, so it is done once in a process.
  final _opened = <String, String>{};

  /// The sealed lines that could not be decrypted the last time.
  final _unreadable = <String>{};

  List<String> _unopened(List<String> lines) => [
    for (final line in lines)
      if (!_isPlain(line) && !_opened.containsKey(line)) line,
  ];

  /// Decrypts [sealed] into [_opened]. An unreadable one is left out, and
  /// tried again by the next [_openAhead].
  Future<void> _open(List<String> sealed) async {
    if (sealed.isEmpty || cipher == null) return;
    final opened =
        await cipher!.invokeListMethod<String?>('openHidden', sealed) ??
        const <String?>[];
    for (final (i, line) in sealed.indexed) {
      if (opened.elementAtOrNull(i) case final json?) {
        _opened[line] = json;
        _unreadable.remove(line);
      } else {
        _unreadable.add(line);
      }
    }
  }

  /// Decrypts the stored lines before a use of the file takes its turn, a few
  /// at a time, so that a message that must be hidden now does not wait for
  /// thousands of them.
  Future<void> _openAhead() => _opening.run(() async {
    final sealed = _unopened(await _inTurn(_lines));
    for (var i = 0; i < sealed.length; i += _batch) {
      await _open(sealed.skip(i).take(_batch).toList());
    }
  });

  final _opening = _Turns();

  /// How many lines are encrypted or decrypted before others get a turn.
  static const _batch = 50;

  /// Deletes every record hidden more than [retention] before [now]
  /// (default: the current time) and returns how many were deleted (HLD
  /// §2.4). It counts from when the message was hidden, not received, because
  /// the setup cleanup also hides messages that are already old. Records
  /// of the native fallback follow the same rule.
  ///
  /// A record from an older version does not say when it was hidden. It gets
  /// [now] as that time, so the user still has the full [retention] to find it.
  ///
  /// A line that cannot be decrypted has no readable date, so it is kept.
  /// The file is rewritten only when something changed.
  Future<int> purgeExpired({DateTime? now}) async {
    final time = now ?? DateTime.now();
    await _openAhead();
    var deleted = 0;
    var more = true;
    while (more) {
      final (count, unfinished) = await _inTurn(() => _purgeSome(time));
      deleted += count;
      more = unfinished;
    }
    return deleted;
  }

  /// One turn of [purgeExpired]: how many it deleted, and whether records are
  /// left that do not say when they were hidden.
  Future<(int, bool)> _purgeSome(DateTime time) async {
    final cutoff = _cutoff(time);
    final kept = <String>[];
    // The same records, readable; null when unreadable.
    final keptRecords = <String?>[];
    var deleted = 0;
    var dated = 0;
    var more = false;
    for (final (line, json) in await _read()) {
      if (json == null) {
        kept.add(line);
        keptRecords.add(null);
        continue;
      }
      final record = jsonDecode(json) as Map<String, Object?>;
      final hiddenAt = record[_hiddenAtKey] as num?;
      if (hiddenAt == null) {
        // The same record, whenever it was hidden.
        keptRecords.add(json);
        if (dated == _batch) {
          kept.add(line);
          more = true;
        } else {
          kept.add(await _seal(_withHiddenAt(record, time)));
          dated++;
        }
      } else if (hiddenAt < cutoff) {
        deleted++;
      } else {
        kept.add(line);
        keptRecords.add(json);
      }
    }
    if (deleted + dated > 0) await _replace(kept);
    await _deleteUnusedMms(keptRecords);
    return (deleted, more);
  }

  /// Picture messages are too large for a line, so each is a file here,
  /// encrypted like the lines. Its record in [file] has its id.
  Directory get _mmsFolder => Directory('${file.parent.path}/hidden_mms');

  File _mmsFile(String id) => File('${_mmsFolder.path}/$id');

  Future<void> _writeMms(String id, Uint8List pdu) async {
    final target = _mmsFile(id);
    final sealed = await _seal(base64.encode(pdu));
    await target.parent.create(recursive: true);
    final copy = File('${target.path}.tmp');
    await copy.writeAsString(sealed, flush: true);
    await copy.rename(target.path);
  }

  /// The picture message kept by [add], or null when it is gone or cannot
  /// be decrypted.
  Future<Uint8List?> readMms(String id) async {
    final source = _mmsFile(id);
    if (!await source.exists()) return null;
    final sealed = await source.readAsString();
    final plain = cipher == null
        ? sealed
        : (await cipher!.invokeListMethod<String?>('openHidden', [
            sealed,
          ]))?.first;
    return plain == null ? null : base64.decode(plain);
  }

  Future<void> _deleteMms(String id) async {
    final kept = _mmsFile(id);
    if (await kept.exists()) await kept.delete();
  }

  /// Deletes every picture message that none of the [records] is about. Does
  /// nothing when one is unreadable (null): it may be that one's.
  Future<void> _deleteUnusedMms(List<String?> records) async {
    if (records.contains(null) || !await _mmsFolder.exists()) return;
    final used = {
      for (final json in records)
        BlockedSms.fromJson(jsonDecode(json!) as Map<String, Object?>).mms,
    };
    await for (final entry in _mmsFolder.list()) {
      if (!used.contains(entry.uri.pathSegments.last)) await entry.delete();
    }
  }

  /// How long a blocked message is kept after it was hidden.
  static const retention = Duration(days: 30);

  /// Records hidden before this are expired at [time].
  static int _cutoff(DateTime time) =>
      time.subtract(retention).millisecondsSinceEpoch;

  /// When a record was hidden, in its JSON; must match
  /// `SmsBackgroundEngine.kt`.
  static const _hiddenAtKey = 'hiddenAt';

  static String _withHiddenAt(Map<String, Object?> record, DateTime time) =>
      jsonEncode({...record, _hiddenAtKey: time.millisecondsSinceEpoch});

  /// Encrypts the plain lines an older version (or the native fallback when
  /// the Keystore failed) left in the file. Does nothing when there are none.
  Future<void> sealPlainLines() async {
    while (await _inTurn(_sealSome)) {}
  }

  /// One turn of [sealPlainLines]; says whether plain lines are left.
  Future<bool> _sealSome() async {
    if (cipher == null) return false;
    final lines = await _lines();
    var sealed = 0;
    for (var i = 0; i < lines.length && sealed < _batch; i++) {
      if (!_isPlain(lines[i])) continue;
      lines[i] = await _seal(lines[i]);
      sealed++;
    }
    if (sealed > 0) await _replace(lines);
    return lines.any(_isPlain);
  }

  /// Moves the messages the native fallback hid into [file]. A new one can
  /// arrive at any moment, in its own file, so it is never overwritten.
  Future<void> _takeFallback() async {
    final folder = Directory('${file.parent.path}/$fallbackFolder');
    if (!await folder.exists()) return;
    final waiting = [
      await for (final entry in folder.list())
        if (entry is File && entry.path.endsWith(fallbackEnding)) entry,
    ]..sort((a, b) => a.path.compareTo(b.path));
    if (waiting.isEmpty) return;
    // Already there when the app stopped before the delete below.
    final known = {if (await file.exists()) ...await file.readAsLines()};
    for (final entry in waiting) {
      final line = (await entry.readAsString()).trim();
      if (line.isNotEmpty && !known.contains(line)) {
        // The line break comes first as well, so that a line that was cut off
        // (the phone went off) does not spoil this one.
        await file.writeAsString(
          '\n$line\n',
          mode: FileMode.append,
          flush: true,
        );
      }
      await entry.delete();
    }
  }

  /// Uses of the file, one after another, so that a message hidden while the
  /// file is rewritten is not lost.
  final _uses = _Turns();
  Future<T> _inTurn<T>(Future<T> Function() use) => _uses.run(use);

  final _moves = _Turns();

  /// Runs [move], which moves one message between this store and the phone's
  /// SMS store, after the moves before it. Otherwise the cleanup could delete
  /// the copy that a release at the same moment relies on, and the message
  /// would be gone from both. A move must not start another one.
  Future<T> moveInTurn<T>(Future<T> Function() move) => _moves.run(move);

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

/// Runs actions one after another.
class _Turns {
  Future<void> _last = Future.value();

  Future<T> run<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    // The caller gets the error of its own action; the next one still runs.
    _last = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}
