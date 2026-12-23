import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';

/// Keeps the PIN in memory: widget tests cannot wait for real files.
class _MemoryPinStore implements PinStore {
  String? pin;
  bool locked = false;

  @override
  Future<bool> isSet() async => pin != null;

  @override
  Future<void> set(String pin) async => this.pin = pin;

  @override
  Future<PinCheck> check(String pin) async => locked
      ? PinCheck.locked
      : pin == this.pin
      ? PinCheck.correct
      : PinCheck.wrong;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyWhitelistStore implements PersonalWhitelistStore {
  @override
  Future<PersonalWhitelist> read() async => const PersonalWhitelist();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const he = Strings.he;
  late _MemoryPinStore store;

  Future<void> openSettings(
    WidgetTester tester, {
    String? pin,
    Locale locale = const Locale('he'),
  }) async {
    store = _MemoryPinStore()..pin = pin;
    final whitelist = WhitelistController(_EmptyWhitelistStore());
    addTearDown(whitelist.dispose);
    await tester.runAsync(whitelist.load);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        whitelist: whitelist,
        pinStore: store,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
    final strings = Strings.forLanguage(locale.languageCode);
    await tester.tap(find.byTooltip(strings.settings));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String pin) async {
    await tester.enterText(find.byType(TextField), pin);
    await tester.tap(find.text(he.pinContinue));
    await tester.pumpAndSettle();
  }

  testWidgets('the first time the user chooses a PIN, twice', (tester) async {
    await openSettings(tester);
    expect(find.text(he.pinChoose), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);

    await type(tester, '1234');
    expect(find.text(he.pinRepeat), findsOneWidget);
    await type(tester, '9999');
    expect(find.text(he.pinMismatch), findsOneWidget);
    expect(store.pin, isNull);

    await type(tester, '1234');
    await type(tester, '1234');
    expect(store.pin, '1234');
    expect(find.text(he.trustedList), findsOneWidget);
  });

  testWidgets('the keyboard keeps working from step to step', (tester) async {
    await openSettings(tester);
    // Straight into the open keyboard: enterText would focus the field again
    // and hide a keyboard that lost it.
    for (final pin in ['1234', '9999', '1234', '1234']) {
      expect(tester.testTextInput.hasAnyClients, isTrue);
      tester.testTextInput.enterText(pin);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    expect(store.pin, '1234');
    expect(find.text(he.trustedList), findsOneWidget);
  });

  testWidgets('only the right PIN opens the settings, every time', (
    tester,
  ) async {
    await openSettings(tester, pin: '1234');
    expect(find.text(he.pinEnter), findsOneWidget);
    await type(tester, '12');
    expect(find.text(he.pinTooShort), findsOneWidget);
    await type(tester, '0000');
    expect(find.text(he.pinWrong), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);
    await type(tester, '1234');
    expect(find.text(he.trustedList), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(he.settings));
    await tester.pumpAndSettle();
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);
  });

  /// What Android reports when the user leaves the app, and comes back.
  Future<void> leaveAndReturn(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('after the background the PIN is asked again', (tester) async {
    await openSettings(tester, pin: '1234');
    await type(tester, '1234');
    await leaveAndReturn(tester);
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);

    await type(tester, '0000');
    expect(find.text(he.pinWrong), findsOneWidget);
    // Leaving again does not ask twice.
    await leaveAndReturn(tester);
    await type(tester, '1234');
    expect(find.text(he.trustedList), findsOneWidget);

    await leaveAndReturn(tester);
    expect(find.text(he.pinEnter), findsOneWidget);
  });

  testWidgets('a screen opened from the settings is covered too, and keeps '
      'what the user typed', (tester) async {
    await openSettings(tester, pin: '1234');
    await type(tester, '1234');
    await tester.tap(find.text(he.trustedList));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'MyShop');
    await leaveAndReturn(tester);
    expect(find.text('MyShop'), findsNothing);
    expect(find.text(he.pinEnter), findsOneWidget);

    await type(tester, '1234');
    expect(find.text('MyShop'), findsOneWidget);
    expect(find.text(he.pinEnter), findsNothing);
  });

  testWidgets('back without the PIN returns to the inbox', (tester) async {
    await openSettings(tester, pin: '1234');
    await type(tester, '1234');
    await tester.tap(find.text(he.trustedList));
    await tester.pumpAndSettle();
    await leaveAndReturn(tester);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text(he.inboxTitle), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);
    // And nothing is left that could be opened without it.
    await tester.tap(find.byTooltip(he.settings));
    await tester.pumpAndSettle();
    expect(find.text(he.pinEnter), findsOneWidget);
  });

  testWidgets("behind Android's own dialog the screen stays open", (
    tester,
  ) async {
    await openSettings(tester, pin: '1234');
    await type(tester, '1234');
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text(he.trustedList), findsOneWidget);
    expect(find.text(he.pinEnter), findsNothing);
  });

  testWidgets('after too many tries it says to wait', (tester) async {
    await openSettings(tester, pin: '1234');
    store.locked = true;
    await type(tester, '1234');
    expect(find.text(he.pinLocked), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);
  });

  for (final locale in supportedLanguages) {
    testWidgets('$locale: accessible, also with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSettings(tester, locale: locale);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  }
}
