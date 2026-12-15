import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';

const _address = '+972500000888';

/// A conversation of [count] messages, "הודעה מספר i", oldest first, where
/// the ones listed in [withWord] also say "תרופה".
Future<FakeMessageRepository> _pumpConversation(
  WidgetTester tester, {
  int count = 150,
  Set<int> withWord = const {3, 80, 140},
  String extra = 'Call the DOCTOR',
}) async {
  final repo = FakeMessageRepository();
  final start = DateTime(2026, 1, 1);
  for (var i = 0; i < count; i++) {
    await repo.saveIncoming(
      Message(
        id: 'search-$i',
        address: _address,
        body: withWord.contains(i)
            ? 'הודעה מספר $i: לקחת תרופה?'
            : 'הודעה מספר $i',
        timestamp: start.add(Duration(minutes: i)),
        isIncoming: true,
      ),
    );
  }
  await repo.saveIncoming(
    Message(
      id: 'search-extra',
      address: _address,
      body: extra,
      timestamp: start.subtract(const Duration(days: 1)),
      isIncoming: true,
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSafeSmsTheme(),
      home: ConversationScreen(repository: repo, address: _address),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.byTooltip(Strings.he.search));
  await tester.pumpAndSettle();
}

/// The bubble currently framed as the shown result.
MessageBubble _currentResult(WidgetTester tester) => tester
    .widgetList<MessageBubble>(find.byType(MessageBubble))
    .singleWhere((b) => b.isCurrentResult);

void main() {
  testWidgets('search finds every message with the word, also old ones '
      'not loaded yet, and starts at the newest', (tester) async {
    await _pumpConversation(tester);
    await _openSearch(tester);
    // The reply box makes room for the search bar.
    expect(find.text(Strings.he.send), findsNothing);

    await tester.enterText(find.byType(TextField), 'תרופה');
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.resultOf(1, 3)), findsOneWidget);
    expect(_currentResult(tester).message.id, 'search-140');
  });

  testWidgets('the up arrow goes to older results and down to newer, '
      'scrolling each into view', (tester) async {
    await _pumpConversation(tester);
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'תרופה');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(Strings.he.olderResult));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.resultOf(2, 3)), findsOneWidget);
    expect(_currentResult(tester).message.id, 'search-80');

    await tester.tap(find.byTooltip(Strings.he.olderResult));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.resultOf(3, 3)), findsOneWidget);
    expect(_currentResult(tester).message.id, 'search-3');
    // The oldest result is on screen, so it was scrolled to.
    expect(
      find.textContaining('הודעה מספר 3:', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip(Strings.he.newerResult));
    await tester.pumpAndSettle();
    expect(_currentResult(tester).message.id, 'search-80');
  });

  testWidgets('search ignores upper and lower case', (tester) async {
    await _pumpConversation(tester, count: 5, withWord: const {});
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'doctor');
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.resultOf(1, 1)), findsOneWidget);
    expect(_currentResult(tester).message.id, 'search-extra');
  });

  testWidgets('a word that is not there says so', (tester) async {
    await _pumpConversation(tester, count: 5);
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'בננה');
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.searchNoResults), findsOneWidget);
  });

  testWidgets('closing the search, or pressing back, brings the reply box '
      'back and keeps the conversation open', (tester) async {
    await _pumpConversation(tester, count: 5);
    await _openSearch(tester);
    await tester.tap(find.byTooltip(Strings.he.closeSearch));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.send), findsOneWidget);

    await _openSearch(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.send), findsOneWidget);
    expect(find.byType(ConversationScreen), findsOneWidget);
  });
}
