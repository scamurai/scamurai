import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/notification_taps.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';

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

  testWidgets('a chat opened from a notification shows the contact name and '
      'label, not the number', (tester) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        notificationTaps: FakeNotificationTaps(launch: '+972500000001'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.text('מיכל'), findsWidgets);
    expect(find.text('+972500000001'), findsNothing);
    expect(find.text(Strings.he.knownContact), findsOneWidget);
  });

  testWidgets('a chat with no messages yet asks the contacts for the name', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSafeSmsTheme(),
        home: ConversationScreen(
          repository: _ContactsOnly(),
          address: '+972503719031',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('דנה'), findsOneWidget);
    expect(find.text('+972503719031'), findsNothing);
    expect(find.text(Strings.he.knownContact), findsOneWidget);
  });

  testWidgets('opening a conversation removes its notification, and so '
      'does leaving it', (tester) async {
    final taps = FakeNotificationTaps();
    await tester.pumpWidget(
      SafeSmsApp(repository: FakeMessageRepository(), notificationTaps: taps),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('מיכל'));
    await tester.pumpAndSettle();
    expect(taps.cleared, hasLength(1));

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(taps.cleared, hasLength(2));
    expect(taps.cleared.toSet(), hasLength(1));
  });
}

/// No messages with the sender, but the phone's contacts know them.

class _ContactsOnly extends FakeMessageRepository {
  @override
  Future<String?> contactName(String address) async =>
      address == '+972503719031' ? 'דנה' : null;
}
