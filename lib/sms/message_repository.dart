/// The App team's internal handshake: how screens get messages.
///
/// A2 implements it on the phone's SMS store, A1 feeds incoming messages into
/// it, A3 builds the screens on [FakeMessageRepository] until A2 is ready.
/// Change it only when the App team agrees.
library;

import '../filter/sms_filter.dart';

/// One SMS in a conversation, incoming or sent.
class Message {
  /// Creates a message.
  const Message({
    required this.id,
    required this.address,
    required this.body,
    required this.timestamp,
    required this.isIncoming,
    this.contactName,
  });

  /// Unique within the repository.
  final String id;

  /// The other side's phone number or sender ID; groups the conversation.
  final String address;

  /// Full message text.
  final String body;

  /// When it was received or sent.
  final DateTime timestamp;

  /// True if received, false if sent by the user.
  final bool isIncoming;

  /// Saved contact name, or null if [address] is not a saved contact.
  /// Non-null means the "Known contact" trust label (the only one in the MVP).
  final String? contactName;
}

/// Where the screens read messages from and send them through.
abstract interface class MessageRepository {
  /// The latest message of every conversation, newest first.
  Future<List<Message>> conversations();

  /// Every message with [address], oldest first.
  Future<List<Message>> messages(String address);

  /// Sends [body] to [address] and stores it as sent.
  Future<void> send(String address, String body);

  /// Stores a received message the filter judged [Verdict.safe] (called by A1).
  /// Blocked messages never come here; they go to the hidden store.
  Future<void> saveIncoming(Message message);

  /// The saved contact name for [address], or null if it is not a saved
  /// contact. Matches the number however it is written (+972 or 05).
  Future<String?> contactName(String address);

  /// Every message stored from now on, incoming or sent.
  Stream<Message> get newMessages;
}
