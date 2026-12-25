import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/highlight.dart';
import 'package:safesms/ui/strings.dart';

/// One message for each way an emoji can be built.
const _bodies = {
  'one emoji': 'מזל טוב 🎉',
  'only emojis': '😀😂🥰',
  'heart with a variation selector': 'אוהבת אותך ❤️',
  'skin tone': 'תודה 👍🏽',
  'joined family': 'כל המשפחה 👨‍👩‍👧‍👦 מגיעה',
  'flag': 'חג שמח 🇮🇱',
  'keycap': 'קומה 3️⃣',
  'between Hebrew, English and numbers': 'נתראה 🕔 17:00 ב-Cafe ☕ אמא',
};

const _address = '+972500000055';

Message _message(String body, {bool incoming = true, String? name}) => Message(
  id: 'emoji',
  address: _address,
  body: body,
  timestamp: DateTime.now(),
  isIncoming: incoming,
  contactName: name,
);

Future<void> _pumpInbox(
  WidgetTester tester,
  FakeMessageRepository repository,
) async {
  await tester.pumpWidget(SafeSmsApp(repository: repository));
  await tester.pumpAndSettle();
}

/// The parts of [span] that are marked as found.
List<String> _marked(TextSpan span) => [
  for (final part in span.children!.cast<TextSpan>())
    if (part.style == kSearchMarkStyle) part.text!,
];

void main() {
  for (final MapEntry(key: name, value: body) in _bodies.entries) {
    testWidgets('inbox and conversation show the whole message: $name', (
      tester,
    ) async {
      final repository = FakeMessageRepository();
      await repository.saveIncoming(_message(body));
      await _pumpInbox(tester, repository);
      expect(find.text(body), findsOneWidget);

      await tester.tap(find.text(body));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(MessageBubble),
          matching: find.text(body),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a reply with emojis is sent and shown unchanged', (
    tester,
  ) async {
    const reply = 'גם אני אותך ❤️👨‍👩‍👧‍👦';
    final repository = FakeMessageRepository();
    await repository.saveIncoming(_message('אוהבת אותך ❤️'));
    await _pumpInbox(tester, repository);
    await tester.tap(find.text('אוהבת אותך ❤️'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), reply);
    await tester.pump();
    await tester.tap(find.text(Strings.he.send));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(MessageBubble),
        matching: find.text(reply),
      ),
      findsOneWidget,
    );
    expect((await repository.messages(_address)).last.body, reply);
  });

  testWidgets('a contact name that starts with an emoji keeps it whole in '
      'the avatar', (tester) async {
    final repository = FakeMessageRepository();
    await repository.saveIncoming(_message('שלום', name: '👩🏽‍⚕️ רופאה'));
    await _pumpInbox(tester, repository);
    expect(find.text('👩🏽‍⚕️'), findsOneWidget);
    expect(find.text('👩🏽‍⚕️ רופאה'), findsOneWidget);
  });

  testWidgets('searching for an emoji finds and marks the message', (
    tester,
  ) async {
    final repository = FakeMessageRepository();
    await repository.saveIncoming(_message('מזל טוב 🎉 סבתא'));
    await _pumpInbox(tester, repository);
    await tester.tap(find.text(Strings.he.searchAll));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '🎉');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final result = tester.widget<Text>(
      find.byWidgetPredicate(
        (w) => w is Text && w.textSpan?.toPlainText() == 'מזל טוב 🎉 סבתא',
      ),
    );
    expect(_marked(result.textSpan! as TextSpan), ['🎉']);
  });

  group('search preview', () {
    // Without spaces the cut can fall anywhere, so try every position.
    for (final emoji in ['🎉', '👍🏽', '👨‍👩‍👧‍👦', '🇮🇱', '❤️', '3️⃣']) {
      test('never starts in the middle of $emoji', () {
        final text = '${emoji * 60}סוף';
        for (var shift = 0; shift < emoji.length; shift++) {
          final snippet = snippetAround(text, 'סוף', before: 40 + shift);
          expect(snippet, startsWith('…$emoji'), reason: 'shift $shift');
          expect(snippet, endsWith('סוף'));
        }
      });
    }

    test('still starts at a word when there is one', () {
      final snippet = snippetAround('${'שלום 🎉 ' * 20}סוף', 'סוף');
      expect(snippet, anyOf(startsWith('…שלום'), startsWith('…🎉')));
    });
  });

  group('marking a match', () {
    test('marks the whole emoji when a part of it matches', () {
      expect(_marked(highlightSpan('תודה 👍🏽!', '👍')!), ['👍🏽']);
      expect(_marked(highlightSpan('אנחנו 👨‍👩‍👧‍👦 כאן', '👩')!), [
        '👨‍👩‍👧‍👦',
      ]);
      expect(_marked(highlightSpan('אוהבת ❤️', '❤')!), ['❤️']);
    });

    test('keeps the text the same', () {
      const text = '👍🏽 תודה 👍 רבה 👍🏽👍🏽';
      final span = highlightSpan(text, '👍')!;
      expect(span.toPlainText(), text);
      expect(_marked(span), ['👍🏽', '👍', '👍🏽', '👍🏽']);
    });
  });
}
