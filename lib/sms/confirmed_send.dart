import 'dart:async';

import 'message_repository.dart';

/// Android could not send the SMS, or did not say in time that it went out.
class SmsNotSent implements Exception {
  /// Creates it.
  const SmsNotSent();

  @override
  String toString() => 'The SMS was not sent';
}

/// An SMS that Android took, and may still fail to send.
class SmsOnItsWay {
  const SmsOnItsWay._(this.wentOut);

  /// Whether it left the phone. Without a signal, or without credit, Android
  /// says so only after [MessageRepository.send] returned. False too when it
  /// says nothing for [confirmationLimit].
  final Future<bool> wentOut;
}

/// How long to wait for Android's answer.
const confirmationLimit = Duration(seconds: 30);

/// Sends [body] to [address] like [MessageRepository.send], and can tell
/// whether it really went out.
///
/// The repository announces the message twice: when it is stored, and again
/// when Android's answer changed it, then with [Message.failed] when it could
/// not be sent. The second can come first.
Future<SmsOnItsWay> sendSms(
  MessageRepository messages,
  String address,
  String body,
) async {
  // To the millisecond, like the time of a stored message.
  final start = DateTime.fromMillisecondsSinceEpoch(
    DateTime.now().millisecondsSinceEpoch,
  );
  final answer = Completer<bool>();
  final seen = <String>{};
  final subscription = messages.newMessages.listen((message) {
    if (message.isIncoming ||
        message.body != body ||
        message.timestamp.isBefore(start) ||
        answer.isCompleted) {
      return;
    }
    if (message.failed) {
      answer.complete(false);
    } else if (!seen.add(message.id)) {
      answer.complete(true);
    }
  });
  try {
    await messages.send(address, body);
  } on Object {
    await subscription.cancel();
    rethrow;
  }
  return SmsOnItsWay._(
    answer.future
        .timeout(confirmationLimit, onTimeout: () => false)
        .whenComplete(subscription.cancel),
  );
}

/// Like [sendSms], and returns only after the SMS went out. Throws when it did
/// not.
Future<void> sendSmsAndConfirm(
  MessageRepository messages,
  String address,
  String body,
) async {
  final sms = await sendSms(messages, address, body);
  if (!await sms.wentOut) throw const SmsNotSent();
}
