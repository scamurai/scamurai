// Accessibility audit of every screen (issue #84): rendered text size,
// screen-reader labels, tap-target size, contrast, and the number of taps
// from the inbox to each action. Results are written up in
// docs/accessibility-audit.md.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/setup/default_sms_role.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/guardian_screens.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';

Future<FakeMessageRepository> _pumpInbox(WidgetTester tester) async {
  final repo = FakeMessageRepository();
  await tester.pumpWidget(SafeSmsApp(repository: repo));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _openConversation(WidgetTester tester) async {
  await _pumpInbox(tester);
  await tester.tap(find.text('מיכל'));
  await tester.pumpAndSettle();
}

/// Writes a reply, so that "Send" shows and gets checked too.
Future<void> _writeReply(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), 'שלום');
  await tester.pumpAndSettle();
  expect(find.text(Strings.he.send), findsOneWidget);
}

/// Opens a conversation whose last sent message failed ("not sent" box).
Future<FakeMessageRepository> _openFailedConversation(
  WidgetTester tester,
) async {
  final repo = await _pumpInbox(tester);
  await tester.tap(find.text('רחל'));
  await tester.pumpAndSettle();
  await repo.send('+972500000003', 'תודה');
  final sent = (await repo.messages('+972500000003')).last;
  repo.announceChanged(
    Message(
      id: sent.id,
      address: sent.address,
      body: sent.body,
      timestamp: sent.timestamp,
      isIncoming: false,
      contactName: sent.contactName,
      failed: true,
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text(Strings.he.notSent), findsOneWidget);
  return repo;
}

Future<void> _openCompose(WidgetTester tester) async {
  await _pumpInbox(tester);
  await tester.tap(find.text(Strings.he.newMessage));
  await tester.pumpAndSettle();
}

Future<void> _openRefusedSetup(WidgetTester tester) async {
  await tester.pumpWidget(
    SafeSmsApp(
      repository: FakeMessageRepository(),
      role: FakeDefaultSmsRole(grantOnRequest: false),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(Strings.he.setupButton));
  await tester.pumpAndSettle();
}

const _guardian = Contact(name: 'דנה', number: '+972500000201');

/// Every guardian screen (issue #229), and the button that leads to one.
final _guardianScreens = <String, Widget>{
  'picking a guardian': GuardianScreen(
    guardian: null,
    contacts: FakeContactsRepository(),
    onPicked: (_) {},
    onRemove: () {},
  ),
  'the picked guardian': GuardianScreen(
    guardian: _guardian,
    contacts: FakeContactsRepository(),
    onPicked: (_) {},
    onRemove: () {},
    error: Strings.he.trustSaveFailed,
  ),
  'the question before a guardian is set': GuardianConfirmScreen(
    guardian: _guardian,
    onYes: () {},
  ),
  'the question before a message is sent': AskGuardianScreen(
    guardian: _guardian,
    text: 'post[.]example/pay',
    onYes: () {},
  ),
  'the button that asks a guardian': Scaffold(
    body: Center(
      child: AskGuardianButton(guardian: _guardian, onPressed: () {}),
    ),
  ),
};

/// Shows [screen], tall enough for all of it.
Future<void> _pumpScreen(WidgetTester tester, Widget screen) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(393, 1400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSafeSmsTheme(),
      home: Directionality(textDirection: TextDirection.rtl, child: screen),
    ),
  );
  await tester.pumpAndSettle();
}

/// The smallest font size a text span asks for, or null if none is set.
double? _smallestFontSize(InlineSpan span) {
  double? smallest;
  span.visitChildren((child) {
    final size = child.style?.fontSize;
    if (size != null && (smallest == null || size < smallest!)) {
      smallest = size;
    }
    return true;
  });
  return smallest;
}

/// Fails if any text on the screen is drawn smaller than [kMinTextSize].
///
/// Looks at what is painted, not at the widgets: a text field's label, for
/// example, is shrunk by a transform when it floats above the field, and
/// only the painted size shows that.
void _expectNoSmallText(WidgetTester tester) {
  var checked = 0;
  for (final render in tester.allRenderObjects) {
    final InlineSpan? span;
    if (render is RenderParagraph) {
      span = render.text;
    } else if (render is RenderEditable) {
      span = render.text;
    } else {
      continue;
    }
    if (span == null || span.toPlainText().trim().isEmpty) continue;
    final size = _smallestFontSize(span);
    if (size == null) continue;
    final scale = render.getTransformTo(null).getMaxScaleOnAxis();
    checked++;
    expect(
      size * scale,
      greaterThanOrEqualTo(kMinTextSize - 0.01),
      reason: '"${span.toPlainText()}" is drawn too small',
    );
  }
  expect(checked, greaterThan(0), reason: 'no text was found to check');
}

/// Flutter's own accessibility checks, the same rules Android's
/// Accessibility Scanner applies: every control has a label, is at least
/// 48 x 48, and its text has enough contrast.
Future<void> _expectAccessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  group('text is at least 20 on', () {
    testWidgets('the inbox', (tester) async {
      await _pumpInbox(tester);
      _expectNoSmallText(tester);
    });

    testWidgets('a conversation', (tester) async {
      await _openConversation(tester);
      await _writeReply(tester);
      _expectNoSmallText(tester);
    });

    testWidgets('a conversation with a message that was not sent', (
      tester,
    ) async {
      await _openFailedConversation(tester);
      _expectNoSmallText(tester);
    });

    testWidgets('the new-message screen', (tester) async {
      await _openCompose(tester);
      _expectNoSmallText(tester);
      // With a typed number: the label floats and "write to" appears.
      await tester.enterText(find.byType(TextField), '0501112222');
      await tester.pumpAndSettle();
      expect(find.text(Strings.he.writeTo), findsOneWidget);
      _expectNoSmallText(tester);
    });

    testWidgets('the setup screen', (tester) async {
      await _openRefusedSetup(tester);
      expect(find.text(Strings.he.setupOpenSettings), findsOneWidget);
      _expectNoSmallText(tester);
    });

    for (final MapEntry(key: name, value: screen) in _guardianScreens.entries) {
      testWidgets(name, (tester) async {
        await _pumpScreen(tester, screen);
        _expectNoSmallText(tester);
      });
    }

    testWidgets('the hint shown on a long press', (tester) async {
      await _openConversation(tester);
      await tester.longPress(find.byType(BackButton));
      await tester.pumpAndSettle();
      _expectNoSmallText(tester);
    });
  });

  group('labels, tap targets and contrast pass on', () {
    testWidgets('the inbox', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpInbox(tester);
      await _expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('a conversation', (tester) async {
      final handle = tester.ensureSemantics();
      await _openConversation(tester);
      await _writeReply(tester);
      await _expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('a conversation with a message that was not sent', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _openFailedConversation(tester);
      await _expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('the new-message screen', (tester) async {
      final handle = tester.ensureSemantics();
      await _openCompose(tester);
      await tester.enterText(find.byType(TextField), '0501112222');
      await tester.pumpAndSettle();
      await _expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('the setup screen', (tester) async {
      final handle = tester.ensureSemantics();
      await _openRefusedSetup(tester);
      await _expectAccessible(tester);
      handle.dispose();
    });
  });

  group('labels, tap targets and contrast pass on', () {
    for (final MapEntry(key: name, value: screen) in _guardianScreens.entries) {
      testWidgets(name, (tester) async {
        final handle = tester.ensureSemantics();
        await _pumpScreen(tester, screen);
        await _expectAccessible(tester);
        handle.dispose();
      });
    }
  });

  group('a screen reader hears', () {
    testWidgets('one inbox row as one button: name, label, time, preview', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpInbox(tester);
      final row = tester.getSemantics(find.text('מיכל'));
      final data = row.getSemanticsData();
      expect(data.label, contains('מיכל'));
      expect(data.label, contains(Strings.he.knownContact));
      expect(data.label, contains('אל תשכחי לקחת את הכדורים'));
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('who wrote each message, with its time', (tester) async {
      final handle = tester.ensureSemantics();
      final repo = await _pumpInbox(tester);
      await tester.tap(find.text('רחל'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'תודה רבה');
      await tester.pump();
      await tester.tap(find.text(Strings.he.send));
      await tester.pumpAndSettle();
      final sent = (await repo.messages('+972500000003')).last;
      expect(sent.isIncoming, isFalse);
      final label = tester
          .getSemantics(
            find.descendant(
              of: find.byType(MessageBubble),
              matching: find.text('תודה רבה'),
            ),
          )
          .getSemanticsData()
          .label;
      expect(label, startsWith(Strings.he.youPrefix.trim()));
      expect(label, contains('תודה רבה'));
      expect(label, contains(':'), reason: 'the time is read with the text');
      handle.dispose();
    });

    testWidgets('"loading" while a screen loads', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
      // First frame: the inbox has not loaded yet.
      expect(find.bySemanticsLabel(Strings.he.loading), findsOneWidget);
      await tester.pumpAndSettle();
      handle.dispose();
    });

    testWidgets('a contact on the new-message screen as one button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _openCompose(tester);
      final data = tester.getSemantics(find.text('יונתן')).getSemanticsData();
      expect(data.label, contains('יונתן'));
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });
  });

  group('within 2 taps of the inbox:', () {
    testWidgets('read a conversation and reach its reply box (1 tap)', (
      tester,
    ) async {
      await _pumpInbox(tester);
      await tester.tap(find.text('מיכל'));
      await tester.pumpAndSettle();
      expect(find.text('אל תשכחי לקחת את הכדורים'), findsOneWidget);
      expect(find.byType(ReplyBox), findsOneWidget);
    });

    testWidgets('start a new message (1 tap) and pick who gets it (2 taps)', (
      tester,
    ) async {
      await _pumpInbox(tester);
      await tester.tap(find.text(Strings.he.newMessage));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.text('יונתן'));
      await tester.pumpAndSettle();
      expect(find.byType(ReplyBox), findsOneWidget);
    });

    testWidgets('send a failed message again (2 taps)', (tester) async {
      // Tap 1 opened the conversation; tap 2 is the button.
      await _openFailedConversation(tester);
      await tester.tap(find.text(Strings.he.tryAgain));
      await tester.pumpAndSettle();
      expect(find.text(Strings.he.notSent), findsNothing);
    });

    testWidgets('go back to the inbox (1 tap from any screen)', (tester) async {
      await _openCompose(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(Strings.he.inboxTitle), findsOneWidget);
    });
  });
}
