// The layout of the guardian screens (issue #229): on small phones, on their
// side and with large text everything can be reached, and each button says
// what was tapped.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/ui/guardian_screens.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/widgets.dart';

const _dana = Contact(name: 'Dana Levi-Abramovich', number: '+972500000201');
const _text =
    'Your parcel waits: post[.]example/pay. '
    'החבילה שלך ממתינה לתשלום, יש לשלם עוד היום.';

class _NoContacts implements ContactsRepository {
  @override
  Future<List<Contact>> search(String query) async => const [];
}

Future<void> _show(
  WidgetTester tester,
  Widget screen, {
  Locale locale = const Locale('he'),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      // Each screen starts afresh.
      key: UniqueKey(),
      theme: buildSafeSmsTheme(),
      locale: locale,
      supportedLocales: const [Locale('he'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => screen)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    80,
    maxScrolls: 100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final (size, keyboard) in [
    (const Size(320, 568), 0.0),
    (const Size(360, 640), 0.0),
    (const Size(360, 640), 300.0),
    (const Size(640, 360), 0.0),
    (const Size(640, 360), 200.0),
  ]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final strings in [Strings.he, Strings.ar]) {
        final locale = Locale(strings == Strings.he ? 'he' : 'ar');
        testWidgets('fits $size, keyboard $keyboard, text $scale, $locale', (
          tester,
        ) async {
          tester.view
            ..devicePixelRatio = 1
            ..physicalSize = size
            ..padding = const FakeViewPadding(top: 24)
            ..viewPadding = const FakeViewPadding(top: 24)
            ..viewInsets = FakeViewPadding(bottom: keyboard);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          Contact? picked;
          await _show(
            tester,
            GuardianScreen(
              guardian: null,
              contacts: FakeContactsRepository(),
              onPicked: (contact) => picked = contact,
              onRemove: () {},
            ),
            locale: locale,
          );
          expect(tester.takeException(), isNull);
          await _tap(tester, find.text('יונתן'));
          expect(picked?.name, 'יונתן');
          expect(tester.takeException(), isNull);
          if (keyboard > 0) return; // The others have nothing to type in.

          var yes = 0;
          await _show(
            tester,
            GuardianConfirmScreen(
              guardian: _dana,
              onYes: () => yes++,
              error: strings.trustSaveFailed,
            ),
            locale: locale,
          );
          await _tap(tester, find.text(strings.guardianConfirm));
          expect(yes, 1);
          expect(tester.takeException(), isNull);

          await _show(
            tester,
            AskGuardianScreen(
              guardian: _dana,
              text: _text,
              onYes: () => yes++,
              error: strings.sendFailed,
            ),
            locale: locale,
          );
          await _tap(tester, find.text(strings.askGuardianConfirm));
          expect(yes, 2);
          expect(tester.takeException(), isNull);

          var removed = false;
          await _show(
            tester,
            GuardianScreen(
              guardian: _dana,
              contacts: FakeContactsRepository(),
              onPicked: (_) {},
              onRemove: () => removed = true,
            ),
            locale: locale,
          );
          await _tap(tester, find.text(strings.guardianRemove));
          expect(removed, isFalse, reason: 'it asks first');
          expect(find.text(strings.guardianRemoveQuestion), findsOneWidget);
          await tester.ensureVisible(find.text(strings.guardianRemoveConfirm));
          await tester.tap(find.text(strings.guardianRemoveConfirm));
          await tester.pumpAndSettle();
          expect(removed, isTrue);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('searching shows the contacts that match, or says there are '
      'none', (tester) async {
    await _show(
      tester,
      GuardianScreen(
        guardian: null,
        contacts: FakeContactsRepository(),
        onPicked: (_) {},
        onRemove: () {},
      ),
    );
    expect(find.byType(PersonRow), findsAtLeastNWidgets(2));
    await tester.enterText(find.byType(TextField), 'יונתן');
    await tester.pumpAndSettle();
    expect(find.byType(PersonRow), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nobody at all');
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.noContactsFound), findsOneWidget);

    await _show(
      tester,
      GuardianScreen(
        guardian: null,
        contacts: _NoContacts(),
        onPicked: (_) {},
        onRemove: () {},
      ),
    );
    expect(find.text(Strings.he.noContactsFound), findsOneWidget);
  });

  testWidgets('the first SMS is mentioned only before it is sent', (
    tester,
  ) async {
    await _show(tester, GuardianConfirmScreen(guardian: _dana, onYes: () {}));
    expect(find.text(Strings.he.guardianGetsFirst), findsOneWidget);
    await _show(
      tester,
      GuardianScreen(
        guardian: _dana,
        contacts: FakeContactsRepository(),
        onPicked: (_) {},
        onRemove: () {},
      ),
    );
    expect(find.text(Strings.he.guardianGetsFirst), findsNothing);
    expect(find.text(Strings.he.guardianGetsAlert), findsOneWidget);
  });

  testWidgets('"cancel" closes the questions without a yes', (tester) async {
    var yes = false;
    for (final screen in [
      GuardianConfirmScreen(guardian: _dana, onYes: () => yes = true),
      AskGuardianScreen(guardian: _dana, text: _text, onYes: () => yes = true),
    ]) {
      await _show(tester, screen);
      await _tap(tester, find.text(Strings.he.cancel));
      expect(find.text('open'), findsOneWidget);
    }
    expect(yes, isFalse);
  });

  testWidgets('cancelling the question keeps the guardian', (tester) async {
    var removed = false;
    await _show(
      tester,
      GuardianScreen(
        guardian: _dana,
        contacts: FakeContactsRepository(),
        onPicked: (_) {},
        onRemove: () => removed = true,
      ),
    );
    await _tap(tester, find.text(Strings.he.guardianRemove));
    await tester.tap(find.text(Strings.he.cancel));
    await tester.pumpAndSettle();
    expect(removed, isFalse);
    expect(find.text(Strings.he.guardianRemove), findsOneWidget);
  });

  testWidgets('the message is shown letter for letter, and no link in it '
      'opens', (tester) async {
    await _show(
      tester,
      AskGuardianScreen(guardian: _dana, text: _text, onYes: () {}),
    );
    final shown = tester.widget<Text>(
      find.descendant(of: find.byType(QuotedText), matching: find.byType(Text)),
    );
    expect(shown.data, _text);
    expect(shown.maxLines, isNull);
  });

  testWidgets('the yes cannot be tapped twice while it is being sent', (
    tester,
  ) async {
    await _show(
      tester,
      const AskGuardianScreen(guardian: _dana, text: _text, onYes: null),
    );
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.enabled, isFalse);
  });

  testWidgets('the button on a hidden message says whom it asks', (
    tester,
  ) async {
    var asked = false;
    await _show(
      tester,
      Scaffold(
        body: AskGuardianButton(guardian: _dana, onPressed: () => asked = true),
      ),
    );
    await tester.tap(find.textContaining(_dana.name));
    expect(asked, isTrue);
  });
}
