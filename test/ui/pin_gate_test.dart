import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/protection_mode.dart';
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

  /// Makes [check] wait, like a slow phone.
  Completer<void>? slow;

  @override
  Future<bool> isSet() async => pin != null;

  @override
  Future<void> set(String pin) async => this.pin = pin;

  @override
  Future<PinCheck> check(String pin) async {
    await slow?.future;
    if (locked) return PinCheck.locked;
    return pin == this.pin ? PinCheck.correct : PinCheck.wrong;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The mode in memory; [read] and [write] wait for [slow].
class _SlowModeStore implements ProtectionModeStore {
  ProtectionMode mode = ProtectionMode.filter;
  Completer<void>? slow;

  @override
  Future<ProtectionMode?> read() async {
    await slow?.future;
    return mode;
  }

  @override
  Future<void> write(ProtectionMode mode) async {
    await slow?.future;
    this.mode = mode;
  }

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
    ProtectionModeStore? modeStore,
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
        modeStore: modeStore,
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

  testWidgets('leaving while the PIN is checked asks for it again', (
    tester,
  ) async {
    await openSettings(tester, pin: '1234');
    final slow = store.slow = Completer<void>();
    await type(tester, '1234');
    await leaveAndReturn(tester);
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text(he.trustedList), findsNothing);
    expect(find.text(he.pinEnter), findsOneWidget);

    store.slow = null;
    await type(tester, '1234');
    expect(find.text(he.trustedList), findsOneWidget);
  });

  testWidgets('the same when the PIN was asked on top of the settings', (
    tester,
  ) async {
    await openSettings(tester, pin: '1234');
    await type(tester, '1234');
    await leaveAndReturn(tester);
    final slow = store.slow = Completer<void>();
    await type(tester, '1234');
    await leaveAndReturn(tester);
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text(he.trustedList), findsNothing);
    expect(find.text(he.pinEnter), findsOneWidget);
  });

  testWidgets('a mode that is saved after the user left does not remove the '
      'PIN', (tester) async {
    final modes = _SlowModeStore();
    await openSettings(tester, pin: '1234', modeStore: modes);
    await type(tester, '1234');
    await tester.tap(find.text(he.modeSetting));
    await tester.pumpAndSettle();
    final slow = modes.slow = Completer<void>();
    await tester.ensureVisible(find.text(he.modeStrict));
    await tester.tap(find.text(he.modeStrict));
    await tester.pump();
    await leaveAndReturn(tester);
    slow.complete();
    await tester.pumpAndSettle();
    expect(modes.mode, ProtectionMode.strict);
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);

    // After the PIN: the settings, since the mode screen has closed.
    await type(tester, '1234');
    expect(find.text(he.trustedList), findsOneWidget);
    expect(find.text(he.modeStrict), findsNothing);
  });

  testWidgets('a screen that opens late does not cover the PIN', (
    tester,
  ) async {
    final modes = _SlowModeStore();
    await openSettings(tester, pin: '1234', modeStore: modes);
    await type(tester, '1234');
    final slow = modes.slow = Completer<void>();
    await tester.tap(find.text(he.modeSetting));
    await tester.pump();
    await leaveAndReturn(tester);
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text(he.modeStrict), findsNothing);
  });

  testWidgets('a screen that closes "the top screen" late does not remove '
      'the PIN', (tester) async {
    await openSettings(tester, pin: '1234');
    await type(tester, '1234');
    await leaveAndReturn(tester);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text(he.trustedList), findsNothing);
    await type(tester, '1234');
    expect(find.text(he.trustedList), findsOneWidget);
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

  test('the note starts with the warning, which a small phone shows above '
      'the keyboard, then says to write the PIN down and what it protects', () {
    for (final (strings, parts) in [
      (
        Strings.he,
        [
          'אי אפשר לשחזר את הקוד.',
          'רשמו אותו במקום בטוח.',
          'הקוד מגן על ההגדרות ועל ההודעות שנחסמו כהונאה.',
        ],
      ),
      (
        Strings.ar,
        [
          'لا يمكن استعادة الرمز.',
          'اكتبه في مكان آمن.',
          'يحمي الرمز الإعدادات والرسائل المحظورة كاحتيال.',
        ],
      ),
    ]) {
      expect(strings.pinChooseNote, parts.join(' '));
    }
  });

  for (final locale in supportedLanguages) {
    testWidgets('$locale: on a small phone the instruction stays in view with '
        'the keyboard open', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(360, 640)
        ..padding = const FakeViewPadding(top: 24)
        ..viewPadding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);
      await openSettings(tester, locale: locale);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();

      final strings = Strings.forLanguage(locale.languageCode);
      final view = tester.getRect(find.byType(SingleChildScrollView));
      final instruction = tester.getRect(find.text(strings.pinChoose));
      final field = tester.getRect(find.byType(TextField));
      expect(instruction.top, greaterThanOrEqualTo(view.top));
      expect(field.top, greaterThanOrEqualTo(instruction.bottom));
      expect(field.bottom, lessThanOrEqualTo(view.bottom));
      expect(find.text(strings.pinChooseNote), findsOneWidget);
    });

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
