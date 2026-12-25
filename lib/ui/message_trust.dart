import 'dart:async';

import 'package:flutter/widgets.dart';

import '../filter/sender_trust.dart';
import '../sms/checked_messages.dart';
import '../sms/message_repository.dart';
import 'whitelist_scope.dart';
import 'widgets.dart';

/// Knows which messages passed the link checks, for the screens. Reads the
/// list again whenever a message arrives.
class CheckedMessagesController extends ChangeNotifier {
  /// Creates the controller on [store]. Call [load] once.
  CheckedMessagesController(this._store, {Stream<Message>? newMessages}) {
    _subscription = newMessages
        ?.where((message) => message.isIncoming)
        .listen((_) => load());
  }

  final CheckedMessages _store;
  StreamSubscription<Message>? _subscription;
  Set<String> _keys = const {};

  /// Reads the list.
  Future<void> load() async {
    try {
      _keys = await _store.read();
    } on Object catch (e) {
      debugPrint('SafeSMS: reading the checked messages failed: $e');
      return;
    }
    if (hasListeners) notifyListeners();
  }

  /// Whether [message] passed the checks when it arrived.
  bool isChecked(Message message) =>
      _keys.isNotEmpty &&
      _keys.contains(
        CheckedMessages.keyOf(
          sender: message.address,
          body: message.body,
          timestamp: message.timestamp,
        ),
      );

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// Gives every screen under it the [CheckedMessagesController].
class CheckedMessagesScope
    extends InheritedNotifier<CheckedMessagesController> {
  /// Provides [controller] to [child]; null means no message is checked.
  const CheckedMessagesScope({
    super.key,
    required CheckedMessagesController? controller,
    required super.child,
  }) : super(notifier: controller);

  /// The controller, or null when the app runs without one (sample data).
  /// The calling widget rebuilds when the list changes.
  static CheckedMessagesController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CheckedMessagesScope>()
      ?.notifier;
}

/// The one trust level of the delivered [message]. The first that fits wins:
/// a saved contact, a trusted sender (the app's list or the user's own), a
/// message whose links were all checked, and otherwise an unknown sender.
///
/// The sender's level follows the contacts and the trusted list as they are
/// now, also for old messages. [contactName] is for a message that does not
/// carry its contact's name.
TrustLevel trustLevelOf(
  BuildContext context,
  Message message, {
  String? contactName,
}) {
  final checked = CheckedMessagesScope.maybeOf(context);
  final sender = senderLevelOf(
    context,
    message.address,
    isContact: (message.contactName ?? contactName) != null,
  );
  return sender == TrustLevel.unknownSender &&
          (checked?.isChecked(message) ?? false)
      ? TrustLevel.checked
      : sender;
}

/// The trust level of the sender with [address], whatever they wrote: never
/// [TrustLevel.checked], which is about one message.
TrustLevel senderLevelOf(
  BuildContext context,
  String address, {
  required bool isContact,
}) {
  if (isContact) return TrustLevel.knownContact;
  final whitelist = WhitelistScope.maybeOf(context)?.whitelist;
  final trust = whitelist?.trustOf(address, isContact: false);
  return switch (trust ?? SenderTrust.unknown) {
    SenderTrust.contact => TrustLevel.knownContact,
    SenderTrust.trustedSender ||
    SenderTrust.personalWhitelist => TrustLevel.trustedSender,
    SenderTrust.unknown => TrustLevel.unknownSender,
  };
}
