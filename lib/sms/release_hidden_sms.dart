import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'hidden_store.dart';
import 'message_repository.dart';
import 'mms_pdu.dart';

/// Moves [sms] from the [hiddenStore] to the phone's SMS store, with the time
/// it was received, so it takes its original place in the conversation.
///
/// It is saved before it is removed from the hidden store, so stopping
/// half-way never loses it, and one that was already saved is not saved
/// twice. It is remembered in [released] before that, so that
/// `cleanExistingSms` never sees it without knowing that the user chose it.
/// The two never move a message at the same moment.
///
/// [readMessages] reads the saved messages of a sender and must throw when it
/// cannot. The message then stays hidden, because it may already be saved.
/// [isMmsSaved] does the same for a picture message, by [BlockedSms.mms].
Future<void> releaseHiddenSms(
  BlockedSms sms, {
  required HiddenStore hiddenStore,
  required MessageRepository repository,
  required ReleasedMessages released,
  required Future<List<Message>> Function(String address, {DateTime? before})
  readMessages,
  required Future<bool> Function(String id) isMmsSaved,
}) => hiddenStore.moveInTurn(() async {
  final mmsId = sms.mms;
  if (mmsId != null) {
    // By its id: two pictures without text can have the same sender and time.
    if (!await isMmsSaved(mmsId)) {
      final pdu = await hiddenStore.readMms(mmsId);
      if (pdu == null) throw StateError('The picture message is not readable');
      await repository.saveIncoming(
        Message(
          id: 'released-$mmsId',
          address: sms.sender,
          body: sms.body,
          timestamp: sms.timestamp,
          isIncoming: true,
          mms: IncomingMms(id: mmsId, content: readMms(pdu), pdu: pdu),
        ),
      );
    }
    await hiddenStore.remove(sms);
    return;
  }
  // Only for an SMS: the cleanup never touches picture messages.
  await released.add(sms);
  final sameTime = await readMessages(
    sms.sender,
    before: sms.timestamp.add(const Duration(milliseconds: 1)),
  );
  final alreadySaved = sameTime.any(
    (message) =>
        message.isIncoming &&
        // A picture message with the same words is another message.
        !message.isMms &&
        message.timestamp == sms.timestamp &&
        message.body == sms.body,
  );
  if (!alreadySaved) {
    await repository.saveIncoming(
      Message(
        id: 'released-${sms.timestamp.microsecondsSinceEpoch}',
        address: sms.sender,
        body: sms.body,
        timestamp: sms.timestamp,
        isIncoming: true,
      ),
    );
  }
  await hiddenStore.remove(sms);
});

/// Remembers which messages the user released. The cleanup runs on every
/// launch and would hide a released scam again without it.
///
/// The file has one line for each message, a hash: neither the text nor the
/// sender can be read from it.
class ReleasedMessages {
  /// Creates the store on [file].
  const ReleasedMessages(this.file);

  /// File name inside the app's files folder.
  static const fileName = 'released_sms.txt';

  /// Where the hashes are kept.
  final File file;

  /// What identifies a message: its sender, time and whole text.
  static String keyOf(String sender, DateTime timestamp, String body) => sha256
      .convert(
        utf8.encode(
          jsonEncode([sender, timestamp.millisecondsSinceEpoch, body]),
        ),
      )
      .toString();

  /// Remembers that the user released [sms].
  Future<void> add(BlockedSms sms) async {
    final key = keyOf(sms.sender, sms.timestamp, sms.body);
    // The line break comes first as well, so that a line that was cut off
    // (the phone went off) does not spoil this one.
    await file.writeAsString('\n$key\n', mode: FileMode.append, flush: true);
  }

  /// The keys of every released message.
  Future<Set<String>> read() async {
    if (!await file.exists()) return const {};
    return {
      for (final line in latin1.decode(await file.readAsBytes()).split('\n'))
        if (line.isNotEmpty) line,
    };
  }
}
