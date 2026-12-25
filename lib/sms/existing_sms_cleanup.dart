import 'package:flutter/foundation.dart';

import '../filter/sms_filter.dart';
import 'cleanup_record.dart';
import 'hidden_store.dart';
import 'incoming_sms_handler.dart' show ContactLookup;
import 'message_repository.dart';
import 'release_hidden_sms.dart';

/// Setup cleanup (HLD §1.4.2, T-5.2.1): runs the [filter] over the messages
/// already in the phone's SMS store and moves every one it does not judge
/// safe to the [hiddenStore]. Safe messages, and those the user [released]
/// from the spam folder, are not touched.
///
/// [readInbox] returns the received messages on the phone and [delete]
/// removes one by its [Message.id]. Returns how many were removed.
///
/// Does nothing when the [record] says that all messages were already checked
/// with the current rules. A run that checked and moved everything it had to
/// is written there; any other run is repeated at the next start. [readInbox]
/// and [delete] must therefore throw when Android refuses them.
///
/// Safe to run again: a message is written to the hidden store before it is
/// deleted, and one that is already there is not written twice, so stopping
/// half-way or running twice neither loses nor duplicates a message.
///
/// Does nothing while [canReadContacts] answers false: without contacts
/// every sender looks unknown, and a saved contact's message could be removed.
/// Even with the permission the contacts can be unreadable, so [lookupContact]
/// is asked again just before a message is moved. If it throws, the cleanup
/// stops; the rest waits for the next start.
Future<int> cleanExistingSms({
  required SmsFilter filter,
  required HiddenStore hiddenStore,
  required ReleasedMessages released,
  required Future<List<Message>> Function() readInbox,
  required Future<void> Function(String id) delete,
  required Future<bool> Function() canReadContacts,
  required ContactLookup lookupContact,
  required CleanupRecord record,
}) async {
  final state = await record.state();
  if (await record.isDone(state)) return 0;
  if (!await canReadContacts()) {
    debugPrint('SafeSMS: setup cleanup skipped, contacts are not readable');
    return 0;
  }
  final hidden = {
    for (final sms in await hiddenStore.all())
      // The phone's messages here are SMS. A hidden picture message with the
      // same words is another message.
      if (sms.mms == null)
        ReleasedMessages.keyOf(sms.sender, sms.timestamp, sms.body),
  };
  final inbox = await readInbox();
  var removed = 0;
  var complete = true;
  for (final message in inbox) {
    final verdict = filter.decide(
      Sms(
        sender: message.address,
        body: message.body,
        timestamp: message.timestamp,
        isContact: message.contactName != null,
      ),
    );
    if (verdict == Verdict.safe) continue;
    final key = ReleasedMessages.keyOf(
      message.address,
      message.timestamp,
      message.body,
    );
    try {
      if (await lookupContact(message.address) != null) continue;
    } on Object catch (e) {
      debugPrint('SafeSMS: setup cleanup stopped, reading contacts failed: $e');
      complete = false;
      break;
    }
    try {
      final moved = await hiddenStore.moveInTurn(() async {
        // Read now, because the user may have just released it. That also
        // makes [hidden] out of date for this message.
        if ((await released.read()).contains(key)) return false;
        final sms = BlockedSms(
          sender: message.address,
          body: message.body,
          timestamp: message.timestamp,
          verdict: verdict.name,
        );
        // The record that [hidden] knows may be gone since then, and the
        // message on the phone would be the only copy.
        if (hidden.add(key) || !await hiddenStore.containsMessage(sms)) {
          await hiddenStore.add(sms);
        }
        await delete(message.id);
        return true;
      });
      if (moved) removed++;
    } on Object catch (e) {
      // Keep going: one stubborn message must not protect the rest.
      complete = false;
      debugPrint('SafeSMS: cleaning an existing SMS failed: $e');
    }
  }
  debugPrint(
    'SafeSMS: setup cleanup removed $removed of ${inbox.length} messages',
  );
  if (complete) {
    try {
      await record.markDone(state);
    } on Object catch (e) {
      debugPrint('SafeSMS: remembering the setup cleanup failed: $e');
    }
  }
  return removed;
}
