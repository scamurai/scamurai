import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/notification_taps.dart';
import 'package:safesms/ui/strings.dart';

void main() {
  testWidgets('a notification that started the app opens its conversation', (
    tester,
  ) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        notificationTaps: FakeNotificationTaps(launch: '+972500000001'),
      ),
    );
    await tester.pumpAndSettle();
    final open = tester.widget<ConversationScreen>(
      find.byType(ConversationScreen),
    );
    expect(open.address, '+972500000001');
    expect(find.byType(ReplyBox), findsOneWidget);
  });

  testWidgets('a notification tapped while the app is open opens its '
      'conversation, even from another chat', (tester) async {
    final taps = FakeNotificationTaps();
    await tester.pumpWidget(
      SafeSmsApp(repository: FakeMessageRepository(), notificationTaps: taps),
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);

    taps.tap('+972500000099');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ConversationScreen>(find.byType(ConversationScreen))
          .address,
      '+972500000099',
    );

    taps.tap('+972500000001');
    await tester.pumpAndSettle();
    final open = find.byType(ConversationScreen);
    expect(open, findsOneWidget);
    expect(tester.widget<ConversationScreen>(open).address, '+972500000001');

    // Back goes to the inbox, not to the previous chat.
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
  });
}
