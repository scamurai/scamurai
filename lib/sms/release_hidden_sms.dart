import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'android_message_repository.dart';
import 'hidden_messages.dart';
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
/// [save] stores a message in the phone's SMS store. [readMessages] reads the
/// saved messages of a sender and must throw when it cannot. The message then
/// stays hidden, because it may already be saved. [isMmsSaved] does the same
/// for a picture message, by [BlockedSms.mms].
Future<void> releaseHiddenSms(
  BlockedSms sms, {
  required HiddenStore hiddenStore,
  required Future<void> Function(Message) save,
  required ReleasedMessages released,
  required ReadMessages readMessages,
  required Future<bool> Function(String id) isMmsSaved,
}) => hiddenStore.moveInTurn(() async {
  // Before it is in the inbox, so that its links never open there.
  await released.add(sms);
  final mmsId = sms.mms;
  if (mmsId != null) {
    // By its id: two pictures without text can have the same sender and time.
    if (!await isMmsSaved(mmsId)) {
      final pdu = await hiddenStore.readMms(mmsId);
      if (pdu == null) throw StateError('The picture message is not readable');
      await save(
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
    await hiddenStore.removeMessage(sms);
    return;
  }
  final message = messageOf(sms);
  if (!await isSaved(message, readMessages)) await save(message);
  // With any verdict: a check at the same moment may have changed it.
  await hiddenStore.removeMessage(sms);
});

/// The hidden [sms] as a received message of the phone.
Message messageOf(BlockedSms sms) => Message(
  id: 'released-${sms.timestamp.microsecondsSinceEpoch}',
  address: sms.sender,
  body: sms.body,
  timestamp: sms.timestamp,
  isIncoming: true,
);

/// Reads the saved messages of a sender before a time, or throws.
typedef ReadMessages =
    Future<List<Message>> Function(String address, {DateTime? before});

/// Whether the phone already has the received [message].
Future<bool> isSaved(Message message, ReadMessages readMessages) async {
  final candidates = await readMessages(
    message.address,
    before: message.timestamp.add(const Duration(milliseconds: 1)),
  );
  return candidates.any(
    (saved) =>
        saved.isIncoming &&
        // A picture message with the same words is another message.
        !saved.isMms &&
        saved.timestamp == message.timestamp &&
        saved.body == message.body,
  );
}

/// The SMS store of the background engine. When the filter answers too late,
/// the message is already in the spam folder and the user may release it
/// before a late "safe" delivers it. [saveIncoming] and a release therefore
/// wait for each other, and the second one does not save the message again.
class BackgroundMessageRepository extends AndroidMessageRepository {
  /// Creates the repository. [channel] is for tests.
  BackgroundMessageRepository({
    required this._hiddenStore,
    required this._released,
    super.channel,
  });

  final HiddenStore _hiddenStore;
  final ReleasedMessages _released;

  @override
  Future<void> saveIncoming(Message message) =>
      _hiddenStore.moveInTurn(() async {
        // The phone's store itself refuses a second copy of a picture message.
        if (message.mms != null) return super.saveIncoming(message);
        final key = ReleasedMessages.keyOf(
          message.address,
          message.timestamp,
          message.body,
        );
        final wasReleased = (await _released.read()).contains(key);
        if (wasReleased && await isSaved(message, readMessages)) return;
        await super.saveIncoming(message);
      });

  /// Like [saveIncoming], for a caller that already has its turn.
  Future<void> saveIncomingInTurn(Message message) =>
      super.saveIncoming(message);

  /// Moves [sms] back to the inbox; see [releaseHiddenSms].
  Future<void> release(BlockedSms sms) => releaseHiddenSms(
    sms,
    hiddenStore: _hiddenStore,
    released: _released,
    save: super.saveIncoming,
    readMessages: readMessages,
    isMmsSaved: hasMms,
  );
}

/// Remembers which messages the user released. The cleanup runs again when
/// the rules change and would hide a released scam without it.
///
/// The links of a released scam also stay closed (see [readScams]).
///
/// The file has one line for each message, a hash: neither the text nor the
/// sender can be read from it. A message that was only hidden because its
/// sender is unknown has a second line, the hash after [_notScam].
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
    final lines = [
      if (HiddenGroup.of(sms.verdict) == HiddenGroup.unknownSenders)
        '$_notScam$key',
      key,
    ];
    await file.writeAsString(
      '\n${lines.join('\n')}\n',
      mode: FileMode.append,
      flush: true,
    );
  }

  static const _notScam = 'not-scam:';

  /// The keys of the released messages that were hidden as a scam. Also those
  /// released before the app kept the difference.
  Future<Set<String>> readScams() async {
    final lines = await read();
    return {
      for (final line in lines)
        if (!line.startsWith(_notScam) && !lines.contains('$_notScam$line'))
          line,
    };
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
