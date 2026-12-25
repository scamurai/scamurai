import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/protection_mode.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/setup/default_sms_role.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';

/// Keeps the mode in memory: widget tests cannot wait for real files.
class _MemoryModeStore implements ProtectionModeStore {
  ProtectionMode? mode;
  bool fails = false;

  @override
  File get file => throw UnimplementedError();

  @override
  Future<ProtectionMode?> read() async => mode;

  @override
  Future<void> write(ProtectionMode mode) async {
    if (fails) throw const FileSystemException('disk');
    this.mode = mode;
  }
}

class _EmptyWhitelistStore implements PersonalWhitelistStore {
  @override
  Future<PersonalWhitelist> read() async => const PersonalWhitelist();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const he = Strings.he;
  late _MemoryModeStore store;

  setUp(() => store = _MemoryModeStore());

  Future<void> pumpApp(
    WidgetTester tester, {
    bool held = false,
    FakeDefaultSmsRole? role,
    Locale locale = const Locale('he'),
  }) async {
    final whitelist = WhitelistController(_EmptyWhitelistStore());
    addTearDown(whitelist.dispose);
    await tester.pumpWidget(
      SafeSmsApp(
        key: UniqueKey(),
        repository: FakeMessageRepository(),
        role: role ?? FakeDefaultSmsRole(held: held),
        whitelist: whitelist,
        modeStore: store,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapChoice(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  for (final (mode, label) in [
    (ProtectionMode.strict, he.modeStrict),
    (ProtectionMode.filter, he.modeFilter),
  ]) {
    testWidgets('setup asks once and keeps ${mode.name}', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text(he.setupButton));
      await tester.pumpAndSettle();
      expect(find.text(he.modeQuestion), findsOneWidget);
      expect(find.text(he.inboxTitle), findsNothing);
      expect(store.mode, isNull);
      expect(find.byIcon(Icons.check_circle), findsNothing);

      await tapChoice(tester, label);
      expect(store.mode, mode);
      expect(find.text(he.inboxTitle), findsOneWidget);

      // After a restart the user is not asked again.
      await pumpApp(tester, held: true);
      expect(find.text(he.modeQuestion), findsNothing);
      expect(find.text(he.inboxTitle), findsOneWidget);
    });
  }

  testWidgets('a user who already has the app is asked too', (tester) async {
    await pumpApp(tester, held: true);
    expect(find.text(he.modeQuestion), findsOneWidget);
  });

  testWidgets('a failed save is said, and the user can try again', (
    tester,
  ) async {
    store.fails = true;
    await pumpApp(tester, held: true);
    await tapChoice(tester, he.modeStrict);
    expect(find.text(he.modeSaveFailed), findsOneWidget);
    expect(find.text(he.inboxTitle), findsNothing);

    store.fails = false;
    await tapChoice(tester, he.modeStrict);
    expect(find.text(he.inboxTitle), findsOneWidget);
  });

  testWidgets('settings show the choice and change it', (tester) async {
    store.mode = ProtectionMode.filter;
    await pumpApp(tester, held: true);
    await tester.tap(find.byTooltip(he.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.modeSetting));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    await tapChoice(tester, he.modeStrict);
    expect(store.mode, ProtectionMode.strict);
    expect(find.text(he.settings), findsOneWidget);
  });

  testWidgets('without access to the contacts strict mode warns, until it is '
      'given', (tester) async {
    final role = FakeDefaultSmsRole(held: true)..contactsAllowed = false;
    await pumpApp(tester, role: role);
    expect(find.text(he.modeStrictNoContacts), findsOneWidget);

    // Back from the phone's settings.
    role.contactsAllowed = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text(he.modeStrictNoContacts), findsNothing);
  });

  testWidgets('with access to the contacts there is no warning', (
    tester,
  ) async {
    await pumpApp(tester, held: true);
    expect(find.text(he.modeStrictNoContacts), findsNothing);
  });

  test('the note is honest and does not mention AI', () {
    for (final (strings, folder) in [
      (Strings.he, 'לתיקיית הספאם'),
      (Strings.ar, Strings.ar.spamFolder),
    ]) {
      expect(strings.modeFilterNote, contains('100%'));
      for (final number in ['22', '23', '21']) {
        expect(strings.modeFilterNumbers, contains(number));
      }
      // Both notes call the folder by the name it has on the screen.
      expect(strings.modeStrictNote, contains(folder));
      expect(strings.modeFilterNote, contains(folder));
      final all = strings.modeFilterNote + strings.modeFilterNumbers;
      for (final word in ['AI', 'בינה', 'ذكاء']) {
        expect(all, isNot(contains(word)));
      }
    }
  });

  for (final locale in supportedLanguages) {
    testWidgets('$locale: accessible, also with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester, held: true, locale: locale);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  }
}
