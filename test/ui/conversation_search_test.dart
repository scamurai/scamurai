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
  FakeMessageRepository? repository,
}) async {
  final repo = repository ?? FakeMessageRepository();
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

  testWidgets('a long chat is searched in one query, not loaded page by '
      'page, and only the pages up to the result shown are loaded', (
    tester,
  ) async {
    final repo = _CountingRepository();
    await _pumpConversation(
      tester,
      count: 1500,
      withWord: const {5, 1490},
      repository: repo,
    );
    final opening = repo.pageLoads;
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'תרופה');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(repo.searches, 1);
    expect(find.text(Strings.he.resultOf(1, 2)), findsOneWidget);
    // The newest result is on the first page: nothing more was loaded.
    expect(repo.pageLoads, opening);

    // The oldest result is near the start of the chat: a few large pages.
    await tester.tap(find.byTooltip(Strings.he.olderResult));
    await tester.pumpAndSettle();
    expect(_currentResult(tester).message.id, 'search-5');
    expect(repo.pageLoads - opening, lessThanOrEqualTo(3));
  });

  testWidgets('if an older page fails to load, the search stops waiting', (
    tester,
  ) async {
    final repo = _FailingOlderRepository();
    await _pumpConversation(tester, repository: repo);
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'תרופה');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(Strings.he.olderResult));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(Strings.he.olderResult));
    await tester.pumpAndSettle();
    // No endless spinner: the count is back, and the screen still works.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(Strings.he.resultOf(3, 3)), findsOneWidget);
  });

  testWidgets('a screen reader hears the new position when the arrows move', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpConversation(tester);
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'תרופה');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text(Strings.he.resultOf(1, 3))),
      isSemantics(isLiveRegion: true),
    );
    semantics.dispose();
  });
}

/// Counts page loads and searches.
class _CountingRepository extends FakeMessageRepository {
  int pageLoads = 0;
  int searches = 0;

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) {
    pageLoads++;
    return super.messages(address, before: before, limit: limit);
  }

  @override
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  }) {
    searches++;
    return super.search(text, address: address, limit: limit);
  }
}

/// Loads the newest page, but every older page fails.
class _FailingOlderRepository extends FakeMessageRepository {
  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) {
    if (before != null) return Future.error(StateError('disk error'));
    return super.messages(address, before: before, limit: limit);
  }
}
