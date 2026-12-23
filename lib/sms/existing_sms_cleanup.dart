import 'package:flutter/foundation.dart';

import '../filter/sms_filter.dart';
import 'hidden_store.dart';
import 'incoming_sms_handler.dart' show ContactLookup;
import 'message_repository.dart';

/// Setup cleanup (HLD §1.4.2, T-5.2.1): runs the [filter] over the messages
/// already in the phone's SMS store and moves every one it does not judge
/// safe to the [hiddenStore]. Safe messages are not touched.
///
/// [readInbox] returns the received messages on the phone and [delete]
/// removes one by its [Message.id]. Returns how many were removed.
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
  required Future<List<Message>> Function() readInbox,
  required Future<void> Function(String id) delete,
  required Future<bool> Function() canReadContacts,
  required ContactLookup lookupContact,
}) async {
  if (!await canReadContacts()) {
    debugPrint('SafeSMS: setup cleanup skipped, contacts are not readable');
    return 0;
  }
  String key(String sender, DateTime time, String body) =>
      '$sender\n${time.millisecondsSinceEpoch}\n$body';

  final hidden = {
    for (final sms in await hiddenStore.all())
      key(sms.sender, sms.timestamp, sms.body),
  };
  final inbox = await readInbox();
  var removed = 0;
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
    try {
      if (await lookupContact(message.address) != null) continue;
    } on Object catch (e) {
      debugPrint('SafeSMS: setup cleanup stopped, reading contacts failed: $e');
      break;
    }
    try {
      if (hidden.add(key(message.address, message.timestamp, message.body))) {
        await hiddenStore.add(
          BlockedSms(
            sender: message.address,
            body: message.body,
            timestamp: message.timestamp,
            verdict: verdict.name,
          ),
        );
      }
      await delete(message.id);
      removed++;
    } on Object catch (e) {
      // Keep going: one stubborn message must not protect the rest.
      debugPrint('SafeSMS: cleaning an existing SMS failed: $e');
    }
  }
  debugPrint(
    'SafeSMS: setup cleanup removed $removed of ${inbox.length} messages',
  );
  return removed;
}
