import 'dart:async';

import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';

/// Sends like the phone: takes the SMS, and says only later whether it went
/// out. Waits for [slow] before it says so.
class PhoneMessages extends FakeMessageRepository {
  /// Every SMS the app tried to send: the number and the text.
  final sent = <(String, String)>[];

  /// Without it, an SMS is taken and then fails.
  bool signal = true;

  /// Whether the phone does not even take an SMS.
  bool broken = false;

  /// Holds back the answer.
  Completer<void>? slow;

  @override
  Future<void> send(String address, String body) async {
    sent.add((address, body));
    if (broken) throw StateError('not taken');
    await super.send(address, body);
    final stored = (await messages(address)).last;
    unawaited(_answer(stored));
  }

  Future<void> _answer(Message stored) async {
    await slow?.future;
    announceChanged(
      Message(
        id: stored.id,
        address: stored.address,
        body: stored.body,
        timestamp: stored.timestamp,
        isIncoming: false,
        failed: !signal,
      ),
    );
  }
}
