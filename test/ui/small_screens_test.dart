// The conversation, the inbox and "new message" on small phones, with the
// keyboard open and with large text: what the user needs must stay visible.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/setup/default_sms_role.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/widgets.dart';

const _address = '+972500000888';
const _smallPhone = Size(360, 640);
const _smallPhoneOnItsSide = Size(640, 360);
const _normalPhone = Size(393, 807);

/// Sets the phone's size, open keyboard and text size.
void _phone(
  WidgetTester tester,
  Size size, {
  double keyboard = 0,
  double textScale = 1,
}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = const FakeViewPadding(top: 24)
    ..viewPadding = const FakeViewPadding(top: 24)
    ..viewInsets = FakeViewPadding(bottom: keyboard);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _openConversation(
  WidgetTester tester, {
  String? name = 'מיכל',
  String? searchFor,
}) async {
  final repo = FakeMessageRepository();
  for (var i = 0; i < 30; i++) {
    await repo.saveIncoming(
      Message(
        id: 'm$i',
        address: _address,
        body: 'word $i',
        timestamp: DateTime(2026, 1, 1, 9, i),
        isIncoming: true,
        contactName: name,
      ),
    );
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSafeSmsTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ConversationScreen(
          repository: repo,
          address: _address,
          contactName: name,
          searchFor: searchFor,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Nothing lies over [message], from its first line to its last.
void _expectReadable(Finder message) {
  for (final at in [
    Alignment.topCenter,
    Alignment.center,
    const Alignment(0, 0.9),
  ]) {
    expect(message.hitTestable(at: at), findsOneWidget, reason: 'at $at');
  }
}

/// "Known contact" with the name.
final _headerLabel = find.descendant(
  of: find.byType(GlassPanel),
  matching: find.text(Strings.he.knownContact),
);

void main() {
  group('while searching inside a conversation', () {
    testWidgets('the name, "Known contact" and back stay (opened from the '
        'inbox search)', (tester) async {
      _phone(tester, _normalPhone);
      await _openConversation(tester, searchFor: 'word');
      expect(find.byType(SearchField), findsOneWidget);
      expect(find.text('מיכל').hitTestable(), findsOneWidget);
      expect(_headerLabel.hitTestable(), findsOneWidget);
      expect(find.byType(BackButton).hitTestable(), findsOneWidget);
    });

    testWidgets('they stay when opened with the search button, and the back '
        'arrow closes the search', (tester) async {
      _phone(tester, _normalPhone);
      await _openConversation(tester);
      await tester.tap(find.byTooltip(Strings.he.search));
      await tester.pumpAndSettle();
      expect(find.byType(SearchField), findsOneWidget);
      expect(find.text('מיכל').hitTestable(), findsOneWidget);
      expect(_headerLabel.hitTestable(), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(SearchField), findsNothing);
      expect(find.byType(ReplyBox), findsOneWidget);
    });

    testWidgets('an unknown number stays', (tester) async {
      _phone(tester, _smallPhone);
      await _openConversation(tester, name: null, searchFor: 'word');
      expect(find.text(_address).hitTestable(), findsOneWidget);
      expect(find.text(Strings.he.knownContact), findsNothing);
    });
  });

  group('the message being answered is readable on a small phone', () {
    testWidgets('with the keyboard open', (tester) async {
      _phone(tester, _smallPhone, keyboard: 280);
      await _openConversation(tester);
      _expectReadable(find.text('word 29'));
      expect(find.text('מיכל').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on its side', (tester) async {
      _phone(tester, _smallPhoneOnItsSide);
      await _openConversation(tester);
      _expectReadable(find.text('word 29'));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a match in the last line of the first message of a day is not '
      'behind the keyboard', (tester) async {
    _phone(tester, _smallPhone, keyboard: 300);
    final repo = FakeMessageRepository();
    for (var i = 0; i < 30; i++) {
      await repo.saveIncoming(
        Message(
          id: 'm$i',
          address: _address,
          body: i == 15 ? 'one\ntwo\nx\nmatch' : 'word $i',
          timestamp: DateTime(2026, 1, i < 15 ? 1 : 2, 9, i),
          isIncoming: true,
          contactName: 'מיכל',
        ),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSafeSmsTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ConversationScreen(
            repository: repo,
            address: _address,
            contactName: 'מיכל',
            searchFor: 'match',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final view = tester.getRect(find.byType(ListView));
    final text = tester.getRect(
      find.textContaining('match', findRichText: true).last,
    );
    // The last of the four lines, all but its descenders.
    expect(text.bottom - text.height / 8, lessThan(view.bottom));
  });

  testWidgets('opening the keyboard keeps the place in the list and the '
      'text being written', (tester) async {
    _phone(tester, _smallPhone);
    await _openConversation(tester);
    await tester.enterText(find.byType(TextField), 'שלום');
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    final before = list.position.pixels;
    expect(before, greaterThan(100));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(list.mounted, isTrue);
    expect(list.position.pixels, before);
    expect(find.text('שלום'), findsOneWidget);
    expect(find.text(Strings.he.send), findsOneWidget);
  });

  for (final (name, size, keyboard) in [
    ('a small phone with the keyboard open', _smallPhone, 280.0),
    ('a small phone on its side', _smallPhoneOnItsSide, 0.0),
  ]) {
    testWidgets('"no contact found" fits on $name', (tester) async {
      _phone(tester, size, keyboard: keyboard);
      await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.he.newMessage));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'zzqq');
      await tester.pumpAndSettle();
      expect(find.text(Strings.he.noContactsFound), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('at text size $scale "Known contact" is whole and nothing '
        'covers the oldest message', (tester) async {
      _phone(tester, _normalPhone, textScale: scale);
      await _openConversation(tester);
      final label = _headerLabel;
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: label, matching: find.byType(RichText)),
      );
      // As wide as it wants to be: no word is cut off.
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
        ),
      );
      final onScreen = tester.getRect(label);
      expect(onScreen.left, greaterThanOrEqualTo(0));
      expect(onScreen.right, lessThanOrEqualTo(_normalPhone.width));

      for (var i = 0; i < 20; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, 400));
        await tester.pumpAndSettle();
      }
      _expectReadable(find.text('word 0'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a phone number is shown whole in the header', (tester) async {
    _phone(tester, _smallPhone, textScale: 2);
    await _openConversation(tester, name: null);
    final number = find.text(_address);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: number, matching: find.byType(RichText)),
    );
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(
        paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
      ),
    );
    expect(number.hitTestable(), findsOneWidget);
  });

  testWidgets('a drag that starts just under the name card scrolls the list', (
    tester,
  ) async {
    _phone(tester, _normalPhone);
    await _openConversation(tester);
    final fade = tester.getRect(find.byType(HeaderFade));
    final position = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    expect(position.pixels, 0);
    await tester.dragFrom(
      Offset(fade.center.dx, fade.bottom - 8),
      const Offset(0, 200),
    );
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(100));
  });

  testWidgets('the round back button answers near its edge', (tester) async {
    _phone(tester, _normalPhone);
    await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('מיכל'));
    await tester.pumpAndSettle();
    final back = tester.getCenter(find.byType(BackButton));
    await tester.tapAt(back + const Offset(0, 29));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsNothing);
  });

  testWidgets('a screen reader is told which screen opened', (tester) async {
    final handle = tester.ensureSemantics();
    _phone(tester, _normalPhone);
    await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
    await tester.pumpAndSettle();
    bool namesRoute(Finder finder) => tester
        .getSemantics(finder)
        .getSemanticsData()
        .flagsCollection
        .namesRoute;
    expect(namesRoute(find.text(Strings.he.inboxTitle)), isTrue);
    await tester.tap(find.text('מיכל'));
    await tester.pumpAndSettle();
    final title = find.text('מיכל');
    expect(namesRoute(title), isTrue);
    final label = tester.getSemantics(title).getSemanticsData().label;
    expect(label, contains('מיכל'));
    expect(label, contains(Strings.he.knownContact));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();
    expect(namesRoute(find.text(Strings.he.newMessage)), isTrue);
    handle.dispose();
  });

  testWidgets('the round back button of "new message" answers near its edge', (
    tester,
  ) async {
    _phone(tester, _normalPhone);
    await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();
    final back = tester.getCenter(find.byType(BackButton));
    await tester.tapAt(back - const Offset(29, 0));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
  });

  testWidgets('setup after a refusal on a small phone: the banner stands off '
      'the button, and the settings link is in view', (tester) async {
    _phone(tester, _smallPhone);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        role: FakeDefaultSmsRole(grantOnRequest: false),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(HeroButton));
    await tester.tap(find.byType(HeroButton));
    await tester.pumpAndSettle();
    final gap =
        tester.getRect(find.byType(HeroButton)).top -
        tester.getRect(find.byType(MessageBanner)).bottom;
    expect(gap, greaterThanOrEqualTo(24));
    expect(find.text(Strings.he.setupOpenSettings).hitTestable(), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('at text size 2.0 the inbox, "new message" with a typed number '
      'and setup fit', (tester) async {
    _phone(tester, _normalPhone, textScale: 2);
    await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
    await tester.pumpAndSettle();
    expect(find.byType(LargeTitleHeader), findsOneWidget);
    expect(find.byType(PersonRow), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0501234567');
    await tester.pumpAndSettle();
    final row = find.widgetWithText(PersonRow, Strings.he.writeTo);
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.byIcon(Icons.dialpad)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      SafeSmsApp(
        key: UniqueKey(),
        repository: FakeMessageRepository(),
        role: FakeDefaultSmsRole(grantOnRequest: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HeroButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
