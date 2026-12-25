import 'package:flutter/foundation.dart';

import 'hidden_store.dart';
import 'incoming_sms_handler.dart';
import 'message_repository.dart';
import 'release_hidden_sms.dart';

/// Checks the hidden messages again that the filter never finished checking,
/// and returns how many it handled.
///
/// The native side hides a message as `timeout` or `error` when the
/// background engine did not decide it: the engine did not start, was too
/// slow, or Android closed the app. Nobody was told about that message.
/// Only those hidden before [before], the start of this process, are checked.
/// The engine still gets the later ones itself. Expired ones ([now] is the
/// current time) are left for [HiddenStore.purgeExpired].
///
/// Each goes through a handler from [newHandler] as if it just arrived. A safe
/// one is stored with [save] at its original time, with a notification. For
/// any other the record gets the real verdict.
///
/// The record stays until the message is stored elsewhere, so a failure or
/// stopping half-way never loses it: the next start tries again. Every step
/// that moves a message takes its turn with the setup cleanup and a release by
/// the user, and looks at the store again first.
Future<int> checkUndecidedAgain({
  required DateTime before,
  DateTime? now,
  required HiddenStore hiddenStore,
  required ReadMessages readMessages,
  required Future<void> Function(Message) save,
  required IncomingSmsHandler Function({
    required MessageRepository repository,
    required HiddenStore hiddenStore,
    required bool Function() mayNotify,
  })
  newHandler,
}) async {
  final undecided = await hiddenStore.undecided(before: before, now: now);
  var handled = 0;
  for (final sms in undecided) {
    final move = _Move(sms, hiddenStore, save, readMessages);
    try {
      // The app may have stopped between storing it and removing the record.
      if (await move.isDone()) {
        handled++;
        continue;
      }
      await newHandler(
        repository: _Inbox(move),
        hiddenStore: _RealVerdict(move),
        // Not when the user released it meanwhile, or when nothing worked.
        mayNotify: () => move.done,
      ).handle(sender: sms.sender, body: sms.body, timestamp: sms.timestamp);
      if (move.done) handled++;
    } on Object catch (e) {
      debugPrint('SafeSMS: checking a hidden SMS again failed: $e');
    }
  }
  if (undecided.isNotEmpty) {
    debugPrint(
      'SafeSMS: checked $handled of ${undecided.length} undecided messages',
    );
  }
  return handled;
}

/// Moves one undecided record to where it belongs.
class _Move {
  _Move(this.sms, this.store, this.save, this.readMessages);

  final BlockedSms sms;
  final HiddenStore store;
  final Future<void> Function(Message) save;
  final ReadMessages readMessages;

  /// Whether this moved the message.
  bool done = false;

  /// Removes the record if the message is stored elsewhere, or says that the
  /// record is already gone.
  Future<bool> isDone() => store.moveInTurn(() async {
    if (!await store.contains(sms)) return true;
    if (await store.removeIfDecided(sms)) return true;
    if (!await isSaved(messageOf(sms), readMessages)) return false;
    await store.remove(sms);
    return true;
  });

  Future<void> toInbox(Message message) => store.moveInTurn(() async {
    if (!await store.contains(sms)) return;
    if (!await isSaved(message, readMessages)) await save(message);
    done = true;
    try {
      await store.remove(sms);
    } on Object catch (e) {
      // It is stored; the next start removes the record.
      debugPrint('SafeSMS: removing an undecided record failed: $e');
    }
  });

  Future<void> toVerdict(String verdict) => store.moveInTurn(() async {
    if (await store.decide(sms, verdict)) done = true;
  });
}

/// Where the handler stores a safe message.
class _Inbox implements MessageRepository {
  const _Inbox(this._move);

  final _Move _move;

  @override
  Future<void> saveIncoming(Message message) => _move.toInbox(message);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Where the handler hides a message: it is hidden already, so only its
/// verdict changes.
class _RealVerdict extends HiddenStore {
  _RealVerdict(this._move) : super(_move.store.file);

  final _Move _move;

  @override
  Future<void> add(BlockedSms sms, {DateTime? now, Uint8List? pdu}) =>
      _move.toVerdict(sms.verdict);
}
