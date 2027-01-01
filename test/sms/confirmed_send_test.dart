// An SMS counts as sent only when Android says that it went out.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/confirmed_send.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';

import '../phone_messages.dart';

const _number = '+972500000201';

/// Announces [events] while sending, in this order.
class _Scripted extends FakeMessageRepository {
  _Scripted(this.events);

  final List<Message> Function() events;

  @override
  Future<void> send(String address, String body) async =>
      events().forEach(announceChanged);
}

Message _message(
  String id, {
  bool failed = false,
  bool isIncoming = false,
  String body = 'hello',
  DateTime? at,
}) => Message(
  id: id,
  address: _number,
  body: body,
  timestamp: at ?? DateTime.now(),
  isIncoming: isIncoming,
  failed: failed,
);

void main() {
  test('goes out', () async {
    final messages = PhoneMessages();
    await sendSmsAndConfirm(messages, _number, 'hello');
    expect(messages.sent, [(_number, 'hello')]);
  });

  test('throws when Android reports later that it failed', () async {
    final messages = PhoneMessages()..signal = false;
    await expectLater(
      sendSmsAndConfirm(messages, _number, 'hello'),
      throwsA(isA<SmsNotSent>()),
    );
  });

  test('throws what the phone throws when it does not take it', () async {
    final messages = PhoneMessages()..broken = true;
    await expectLater(
      sendSmsAndConfirm(messages, _number, 'hello'),
      throwsStateError,
    );
  });

  test('waits for the answer', () async {
    final messages = PhoneMessages()..slow = Completer();
    final sms = await sendSms(messages, _number, 'hello');
    var done = false;
    unawaited(sms.wentOut.then((_) => done = true));
    await pumpEventQueue();
    expect(done, isFalse);
    messages.slow!.complete();
    expect(await sms.wentOut, isTrue);
  });

  testWidgets('no answer counts as not sent', (tester) async {
    final messages = _Scripted(() => [_message('1')]);
    bool? wentOut;
    final sms = await sendSms(messages, _number, 'hello');
    unawaited(sms.wentOut.then((value) => wentOut = value));
    await tester.pump(confirmationLimit - const Duration(seconds: 1));
    expect(wentOut, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(wentOut, isFalse);
  });

  test('other messages are not the answer', () async {
    final old = DateTime.now().subtract(const Duration(minutes: 5));
    final messages = _Scripted(
      () => [
        _message('2', failed: true, body: 'other'),
        _message('3', failed: true, isIncoming: true),
        _message('4', failed: true, at: old),
        _message('1'),
        _message('1'),
      ],
    );
    await sendSmsAndConfirm(messages, _number, 'hello');
  });
}
