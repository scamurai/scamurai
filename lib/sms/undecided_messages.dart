import 'package:flutter/foundation.dart';

import 'hidden_store.dart';
import 'incoming_sms_handler.dart';
import 'message_repository.dart';
import 'release_hidden_sms.dart';

/// Finds the hidden messages the filter never finished checking, in what
/// [HiddenStore.purgeExpired] reads, and checks them again.
///
/// The native side hides a message as `timeout` or `error` when the
/// background engine did not decide it: the engine did not start, was too
/// slow, or Android closed the app. Nobody was told about that message.
class UndecidedMessages {
  /// Collects messages hidden before [before], the start of this process. The
  /// engine still gets the later ones itself.
  UndecidedMessages({required this.before});

  /// See [UndecidedMessages.new].
  final DateTime before;

  final _undecided = <BlockedSms>[];
  final _decided = <(String, String, DateTime)>{};

  static (String, String, DateTime) _keyOf(BlockedSms sms) =>
      (sms.sender, sms.body, sms.timestamp);

  /// Notes [sms], which was hidden at [hiddenAt].
  void collect(BlockedSms sms, DateTime hiddenAt) {
    if (sms.verdict != 'timeout' && sms.verdict != 'error') {
      _decided.add(_keyOf(sms));
    } else if (hiddenAt.isBefore(before)) {
      _undecided.add(sms);
    }
  }

  /// Gives every collected message to [handler] as if it just arrived: a safe
  /// one goes to the inbox at its original time, with a notification, and any
  /// other is hidden with its real verdict. Returns how many were checked.
  ///
  /// The undecided record is removed only after that, so stopping half-way
  /// never loses a message. One that was already handled then, which
  /// [readMessages] or the hidden store shows, is not handled twice. When a
  /// message cannot be checked it stays hidden until the next start.
  Future<int> checkAgain({
    required IncomingSmsHandler handler,
    required HiddenStore hiddenStore,
    required ReadMessages readMessages,
  }) async {
    var checked = 0;
    for (final sms in _undecided) {
      try {
        if (!_decided.contains(_keyOf(sms)) &&
            !await isSaved(_messageOf(sms), readMessages)) {
          await handler.handle(
            sender: sms.sender,
            body: sms.body,
            timestamp: sms.timestamp,
          );
          _decided.add(_keyOf(sms));
        }
        await hiddenStore.remove(sms);
        checked++;
      } on Object catch (e) {
        debugPrint('SafeSMS: checking a hidden SMS again failed: $e');
      }
    }
    if (_undecided.isNotEmpty) {
      debugPrint(
        'SafeSMS: checked $checked of ${_undecided.length} undecided messages',
      );
    }
    return checked;
  }

  static Message _messageOf(BlockedSms sms) => Message(
    id: 'undecided-${sms.timestamp.microsecondsSinceEpoch}',
    address: sms.sender,
    body: sms.body,
    timestamp: sms.timestamp,
    isIncoming: true,
  );
}
