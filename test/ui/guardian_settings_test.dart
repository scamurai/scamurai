// Naming and removing the guardian in the app's settings (issue #230).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/guardian/guardian.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';

const _dana = Contact(name: 'Dana', number: '+972500000201');
const _gil = Contact(name: 'Gil', number: '+972500000202');

/// In memory: widget tests cannot wait for real files.
class _MemoryGuardian implements GuardianStore {
  Contact? guardian;
  String? toldIn;
  bool broken = false;

  @override
  Future<Contact?> read() async => guardian;

  @override
  Future<void> write(Contact guardian, {String language = 'he'}) async {
    this.guardian = guardian;
    toldIn = language;
  }

  @override
  Future<void> clear() async {
    if (broken) throw StateError('full');
    guardian = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Pin implements PinStore {
  @override
  Future<bool> isSet() async => true;

  @override
  Future<PinCheck> check(String pin) async =>
      pin == '1234' ? PinCheck.correct : PinCheck.wrong;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The settings button is only there with a trusted list.
class _EmptyWhitelistStore implements PersonalWhitelistStore {
  @override
  Future<PersonalWhitelist> read() async => const PersonalWhitelist();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Notes what is sent; waits for [slow] and fails when [broken].
class _Messages extends FakeMessageRepository {
  final sent = <(String, String)>[];
  Completer<void>? slow;
  bool broken = false;

  @override
  Future<void> send(String address, String body) async {
    sent.add((address, body));
    await slow?.future;
    if (broken) throw StateError('no signal');
  }
}

void main() {
  const he = Strings.he;
  late _MemoryGuardian store;
  late _Messages messages;

  setUp(() {
    store = _MemoryGuardian();
    messages = _Messages();
  });

  Future<WhitelistController> trustedList(WidgetTester tester) async {
    final whitelist = WhitelistController(_EmptyWhitelistStore());
    addTearDown(whitelist.dispose);
    await tester.runAsync(whitelist.load);
    return whitelist;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    // A button under the fold is not built before the page scrolls to it.
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        80,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> enterPin(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), '1234');
    await tap(tester, find.text(he.pinContinue));
  }

  Future<void> open(WidgetTester tester, {String language = 'he'}) async {
    final strings = Strings.forLanguage(language);
    await tester.pumpWidget(
      SafeSmsApp(
        key: UniqueKey(),
        repository: messages,
        contacts: FakeContactsRepository([_dana, _gil]),
        whitelist: await trustedList(tester),
        guardian: GuardianController(store, messages),
        pinStore: _Pin(),
        locale: Locale(language),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip(strings.settings));
    expect(find.text(strings.guardianSetting), findsNothing);
    await tester.enterText(find.byType(TextField), '1234');
    await tap(tester, find.text(strings.pinContinue));
    await tap(tester, find.text(strings.guardianSetting));
  }

  testWidgets('without a guardian controller there is no setting', (
    tester,
  ) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: messages,
        whitelist: await trustedList(tester),
        locale: const Locale('he'),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip(he.settings));
    expect(find.text(he.about), findsOneWidget);
    expect(find.text(he.guardianSetting), findsNothing);
  });

  for (final language in ['he', 'ar']) {
    testWidgets('names a contact after a yes, in $language', (tester) async {
      final strings = Strings.forLanguage(language);
      await open(tester, language: language);
      await tap(tester, find.text('Gil'));
      expect(find.text(strings.guardianQuestion), findsOneWidget);
      expect(messages.sent, isEmpty);
      expect(store.guardian, isNull);

      await tap(tester, find.text(strings.guardianConfirm));
      expect(store.guardian?.number, _gil.number);
      expect(messages.sent, [(_gil.number, strings.guardianFirstSms)]);
      expect(store.toldIn, language);
      expect(find.text(strings.guardianQuestion), findsNothing);
      expect(find.text(strings.guardianRemove), findsOneWidget);
      expect(find.text('Dana'), findsNothing);
    });
  }

  testWidgets('cancel names nobody and sends nothing', (tester) async {
    await open(tester);
    await tap(tester, find.text('Gil'));
    await tap(tester, find.text(he.cancel));
    expect(find.text('Dana'), findsOneWidget);
    expect(store.guardian, isNull);
    expect(messages.sent, isEmpty);
  });

  testWidgets('the guardian is still there after a restart, and can be '
      'removed', (tester) async {
    store.guardian = _dana;
    await open(tester);
    expect(find.text('Dana'), findsOneWidget);
    expect(find.text('Gil'), findsNothing);

    await tap(tester, find.text(he.guardianRemove));
    await tap(tester, find.text(he.guardianRemoveConfirm));
    expect(store.guardian, isNull);
    expect(messages.sent, isEmpty);
    expect(find.text('Gil'), findsOneWidget);
  });

  testWidgets('says so when the SMS cannot be sent, and tries again', (
    tester,
  ) async {
    messages.broken = true;
    await open(tester);
    await tap(tester, find.text('Gil'));
    await tap(tester, find.text(he.guardianConfirm));
    expect(find.text(he.guardianFailed), findsOneWidget);
    expect(store.guardian, isNull);

    messages.broken = false;
    await tap(tester, find.text(he.guardianConfirm));
    expect(store.guardian?.number, _gil.number);
    expect(find.text(he.guardianRemove), findsOneWidget);
  });

  testWidgets('says so when the guardian cannot be removed', (tester) async {
    store
      ..guardian = _dana
      ..broken = true;
    await open(tester);
    await tap(tester, find.text(he.guardianRemove));
    await tap(tester, find.text(he.guardianRemoveConfirm));
    expect(find.text(he.guardianFailed), findsOneWidget);
    expect(find.text('Dana'), findsOneWidget);
  });

  testWidgets('two quick taps send one SMS', (tester) async {
    messages.slow = Completer<void>();
    await open(tester);
    await tap(tester, find.text('Gil'));
    await tap(tester, find.text(he.guardianConfirm));
    await tester.tap(find.text(he.guardianConfirm));
    await tester.pumpAndSettle();
    messages.slow!.complete();
    await tester.pumpAndSettle();
    expect(messages.sent, hasLength(1));
    expect(find.text(he.guardianRemove), findsOneWidget);
  });

  testWidgets('leaving the app while it is being sent keeps the PIN on top', (
    tester,
  ) async {
    messages.slow = Completer<void>();
    await open(tester);
    await tap(tester, find.text('Gil'));
    await tap(tester, find.text(he.guardianConfirm));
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
    messages.slow!.complete();
    await tester.pumpAndSettle();
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text(he.guardianRemove), findsNothing);

    await enterPin(tester);
    expect(find.text(he.guardianRemove), findsOneWidget);
    expect(store.guardian?.number, _gil.number);
  });
}
