import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';

void main() {
  test('conversations: one per address, newest first', () async {
    final repo = FakeMessageRepository();
    final convs = await repo.conversations();

    expect(convs.map((m) => m.address).toSet().length, convs.length);
    for (var i = 1; i < convs.length; i++) {
      expect(convs[i - 1].timestamp.isAfter(convs[i].timestamp), isTrue);
    }
  });

  test(
    'send stores the message, emits it, and keeps the contact name',
    () async {
      final repo = FakeMessageRepository();
      final emitted = repo.newMessages.first;

      await repo.send('+972500000001', 'שלום');

      final sent = await emitted;
      expect(sent.isIncoming, isFalse);
      expect(sent.contactName, 'מיכל');
      final thread = await repo.messages('+972500000001');
      expect(thread.last.body, 'שלום');
      expect((await repo.conversations()).first.body, 'שלום');
    },
  );
}
