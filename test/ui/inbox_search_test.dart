import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/strings.dart';

/// The app on the sample data, with the inbox search open and [text] typed.
Future<FakeMessageRepository> _search(
  WidgetTester tester,
  String text, {
  FakeMessageRepository? repository,
}) async {
  final repo = repository ?? FakeMessageRepository();
  await tester.pumpWidget(SafeSmsApp(repository: repo));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(Strings.he.searchAll));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  // Past the pause the search waits for after typing.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('the search hides the new-message button', (tester) async {
    await _search(tester, '');
    expect(find.text(Strings.he.newMessage), findsNothing);
  });

  testWidgets('a contact name finds that conversation', (tester) async {
    await _search(tester, 'מיכל');
    expect(find.text(Strings.he.searchConversations), findsOneWidget);
    expect(find.text('מיכל'), findsWidgets);
  });

  testWidgets('a number finds its conversation however it is written', (
    tester,
  ) async {
    await _search(tester, '050-000-0099');
    expect(find.text(Strings.he.searchConversations), findsOneWidget);
    expect(find.text('+972500000099'), findsOneWidget);
  });

  testWidgets('a word finds the message in any conversation, and tapping it '
      'opens that chat at the message with the word marked', (tester) async {
    await _search(tester, 'כדורים');
    expect(find.text(Strings.he.searchMessages), findsOneWidget);

    await tester.tap(find.textContaining('הכדורים', findRichText: true).last);
    await tester.pumpAndSettle();
    final chat = tester.widget<ConversationScreen>(
      find.byType(ConversationScreen),
    );
    expect(chat.address, '+972500000001');
    expect(find.text(Strings.he.resultOf(1, 1)), findsOneWidget);
    final current = tester
        .widgetList<MessageBubble>(find.byType(MessageBubble))
        .singleWhere((b) => b.isCurrentResult);
    expect(current.message.body, contains('כדורים'));
  });

  testWidgets('back from a chat opened from the results goes straight back '
      'to the results', (tester) async {
    await _search(tester, 'כדורים');
    await tester.tap(find.textContaining('הכדורים', findRichText: true).last);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsNothing);
    expect(find.text(Strings.he.searchMessages), findsOneWidget);
  });

  testWidgets('nothing found says so', (tester) async {
    await _search(tester, 'zzzz');
    expect(find.text(Strings.he.searchNothingFound), findsOneWidget);
  });

  testWidgets('back closes the search and keeps the inbox', (tester) async {
    await _search(tester, 'zzzz');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.newMessage), findsOneWidget);
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
  });

  testWidgets('if the message search fails, it says nothing was found '
      'instead of spinning forever', (tester) async {
    await _search(tester, 'zzzz', repository: _FailingSearchRepository());
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(Strings.he.searchNothingFound), findsOneWidget);
  });
}

class _FailingSearchRepository extends FakeMessageRepository {
  @override
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  }) => Future.error(StateError('no permission'));
}
