/// The App team's internal handshake: how screens get messages.
///
/// A2 implements it on the phone's SMS store, A1 feeds incoming messages into
/// it, A3 builds the screens on [FakeMessageRepository] until A2 is ready.
/// Change it only when the App team agrees.
library;

import 'dart:typed_data';

import '../filter/sms_filter.dart';
import 'mms_pdu.dart';

/// One SMS or picture message (MMS) in a conversation, incoming or sent.
class Message {
  /// Creates a message.
  const Message({
    required this.id,
    required this.address,
    required this.body,
    required this.timestamp,
    required this.isIncoming,
    this.contactName,
    this.failed = false,
    this.pictures = const [],
    this.hasOtherFile = false,
    this.mms,
  });

  /// Unique within the repository.
  final String id;

  /// Whether this is a stored picture message; `SmsStore.kt` marks its id.
  bool get isMms => id.startsWith('mms-');

  /// The other side's phone number or sender ID; groups the conversation.
  final String address;

  /// Full message text.
  final String body;

  /// When it was received or sent.
  final DateTime timestamp;

  /// True if received, false if sent by the user.
  final bool isIncoming;

  /// Saved contact name, or null if [address] is not a saved contact.
  /// Non-null means the "Known contact" trust label; `trustLevelOf` in
  /// `lib/ui/message_trust.dart` picks the others. A known scam website in
  /// [body] shows a warning instead (`lib/ui/scam_link_warning.dart`).
  final String? contactName;

  /// True for a sent message that Android could not send.
  final bool failed;

  /// The pictures of an MMS, for [MessageRepository.picture].
  final List<String> pictures;

  /// True for an MMS with a file the app cannot show, such as a video.
  final bool hasOtherFile;

  /// Only for [MessageRepository.saveIncoming]: the MMS to store. Null for an
  /// SMS, and for every message that is read back.
  final IncomingMms? mms;
}

/// A received MMS on its way to the phone's message store or hidden store.
class IncomingMms {
  /// Creates it.
  const IncomingMms({
    required this.id,
    required this.content,
    required this.pdu,
  });

  /// The same for every copy of the message that the operator sends.
  final String id;

  /// Its text and pictures.
  final MmsContent content;

  /// The message as it was downloaded, for the hidden store.
  final Uint8List pdu;
}

/// How many messages one page of a conversation holds.
const messagePageSize = 100;

/// Where the screens read messages from and send them through.
abstract interface class MessageRepository {
  /// The latest message of every conversation, newest first.
  Future<List<Message>> conversations();

  /// The newest [limit] messages with [address] (only those older than
  /// [before], when given), oldest first. Screens load one page when a
  /// conversation opens and older pages as the user scrolls up, so a long
  /// history does not make opening slow.
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  });

  /// Up to [limit] messages whose text contains [text] (ignoring case),
  /// newest first: from every conversation (the inbox search), or only from
  /// the one with [address] (the search inside a conversation).
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  });

  /// Sends [body] to [address] and stores it as sent.
  Future<void> send(String address, String body);

  /// Sends a [Message.failed] message again, keeping it as the same message
  /// (no copy). Its new state arrives on [newMessages] with the same id.
  Future<void> resend(Message message);

  /// Stores a received message the filter judged [Verdict.safe] (called by A1).
  /// Blocked messages never come here; they go to the hidden store.
  Future<void> saveIncoming(Message message);

  /// The bytes of a picture in [Message.pictures], or null when it is gone.
  Future<Uint8List?> picture(String id);

  /// The saved contact name for [address], or null if it is not a saved
  /// contact. Matches the number however it is written (+972 or 05).
  Future<String?> contactName(String address);

  /// Every message stored from now on, incoming or sent, and every stored
  /// message that changed (for example, a sent message that [Message.failed]).
  /// A changed message keeps its [Message.id].
  Stream<Message> get newMessages;
}
