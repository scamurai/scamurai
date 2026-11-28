import '../filter/sms_filter.dart';
import 'hidden_store.dart';
import 'message_repository.dart';

/// Looks up the saved contact name for an address, or null.
typedef ContactLookup = Future<String?> Function(String address);

/// Shows a "new message" notification for a message from [address];
/// tapping it opens that conversation.
typedef Notify =
    Future<void> Function(String address, String title, String body);

/// What happens to every incoming SMS, in Dart:
///
/// 1. look up whether the sender is a saved contact,
/// 2. ask the [SmsFilter],
/// 3. safe: store in the phone's SMS store and notify;
///    anything else: put in the [HiddenStore] only.
///
/// Pure logic with injected parts, so it is tested without a phone.
class IncomingSmsHandler {
  /// Creates the handler.
  IncomingSmsHandler({
    required this.filter,
    required this.repository,
    required this.hiddenStore,
    required this.lookupContact,
    required this.notify,
  });

  /// Decides safe / suspicious / malicious.
  final SmsFilter filter;

  /// Where safe messages are stored.
  final MessageRepository repository;

  /// Where blocked messages are kept.
  final HiddenStore hiddenStore;

  /// Contact lookup for the "Known contact" label and `Sms.isContact`.
  final ContactLookup lookupContact;

  /// Posts the notification for a safe message.
  final Notify notify;

  /// Handles one incoming SMS and returns the filter's verdict.
  Future<Verdict> handle({
    required String sender,
    required String body,
    required DateTime timestamp,
  }) async {
    String? name;
    try {
      name = await lookupContact(sender);
    } on Object {
      name = null; // No contacts permission: treat as unknown.
    }

    final verdict = filter.decide(
      Sms(
        sender: sender,
        body: body,
        timestamp: timestamp,
        isContact: name != null,
      ),
    );

    if (verdict == Verdict.safe) {
      await repository.saveIncoming(
        Message(
          id: 'incoming-${timestamp.microsecondsSinceEpoch}',
          address: sender,
          body: body,
          timestamp: timestamp,
          isIncoming: true,
          contactName: name,
        ),
      );
      await notify(sender, name ?? sender, body);
    } else {
      await hiddenStore.add(
        BlockedSms(
          sender: sender,
          body: body,
          timestamp: timestamp,
          verdict: verdict.name,
        ),
      );
    }
    return verdict;
  }
}
