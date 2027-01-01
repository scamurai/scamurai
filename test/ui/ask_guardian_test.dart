// Asking the guardian about a hidden message in the spam folder (issue #232).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/guardian/guardian.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/spam_folder_screen.dart';
import 'package:safesms/ui/strings.dart';

const _dana = Contact(name: 'Dana', number: '+972500000201');
const _sender = '0521234567';
const _link = 'לשלם https://post.example/pay';
const _question = 'לשלם post[.]example/pay';

class _MemoryGuardian implements GuardianStore {
  Contact? guardian = _dana;

  @override
  Future<Contact?> read() async => guardian;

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

class _Hidden implements HiddenMessages {
  _Hidden(this.messages);

  final List<BlockedSms> messages;
  int released = 0;

  @override
  Future<List<BlockedSms>> all() async => messages;

  @override
  Future<void> release(BlockedSms sms) async => released++;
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

BlockedSms _sms(String body, [String verdict = 'unknown_sender']) => BlockedSms(
  sender: _sender,
  body: body,
  timestamp: DateTime(2027, 1, 2, 9),
  verdict: verdict,
);

void main() {
  const he = Strings.he;
  late _MemoryGuardian store;
  late _Messages messages;
  late _Hidden hidden;

  setUp(() {
    store = _MemoryGuardian();
    messages = _Messages();
    hidden = _Hidden([_sms(_link), _sms('another message')]);
  });

  Future<void> tap(WidgetTester tester, String text) async {
    final finder = find.text(text);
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

  Future<void> openMessage(
    WidgetTester tester, {
    String language = 'he',
    bool withController = true,
    String body = _link,
  }) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: messages,
        pinStore: _Pin(),
        hiddenMessages: hidden,
        guardian: withController ? GuardianController(store, messages) : null,
        locale: Locale(language),
      ),
    );
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => SpamFolderScreen(messages: hidden),
          ),
        );
    await tester.pumpAndSettle();
    await tap(tester, Strings.forLanguage(language).unknownSenders);
    await tap(tester, body);
  }

  for (final language in ['he', 'ar']) {
    testWidgets('sends what the screen showed after a yes, in $language', (
      tester,
    ) async {
      final strings = Strings.forLanguage(language);
      await openMessage(tester, language: language);
      await tap(tester, strings.askGuardian(_dana.name));
      expect(find.text(strings.askGuardianQuestion), findsOneWidget);
      expect(find.text(_question), findsOneWidget);
      expect(find.textContaining(_sender), findsNothing);
      expect(messages.sent, isEmpty);

      await tap(tester, strings.askGuardianConfirm);
      expect(messages.sent, [(_dana.number, _question)]);
      expect(find.text(strings.askGuardianDone(_dana.name)), findsOneWidget);
      // Back at the message, which is still hidden.
      expect(find.text(strings.askGuardianQuestion), findsNothing);
      expect(find.text(_link), findsOneWidget);
      expect(hidden.released, 0);
    });
  }

  testWidgets('nothing is sent after a cancel', (tester) async {
    await openMessage(tester);
    await tap(tester, he.askGuardian(_dana.name));
    await tap(tester, he.cancel);
    expect(find.text(he.askGuardianQuestion), findsNothing);
    expect(messages.sent, isEmpty);
  });

  testWidgets('works for a message blocked as scam', (tester) async {
    hidden = _Hidden([_sms(_link, 'malicious')]);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: messages,
        pinStore: _Pin(),
        hiddenMessages: hidden,
        guardian: GuardianController(store, messages),
        locale: const Locale('he'),
      ),
    );
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => SpamFolderScreen(messages: hidden),
          ),
        );
    await tester.pumpAndSettle();
    await tap(tester, he.blockedAsScam);
    await tester.enterText(find.byType(TextField), '1234');
    await tap(tester, he.pinContinue);
    await tap(tester, _link);
    await tap(tester, he.askGuardian(_dana.name));
    await tap(tester, he.askGuardianConfirm);
    expect(messages.sent, [(_dana.number, _question)]);
  });

  group('there is no button', () {
    testWidgets('without a guardian', (tester) async {
      store.guardian = null;
      await openMessage(tester);
      expect(find.text(he.releaseMessage), findsOneWidget);
      expect(find.text(he.askGuardian(_dana.name)), findsNothing);
    });

    testWidgets('without a guardian controller', (tester) async {
      await openMessage(tester, withController: false);
      expect(find.text(he.releaseMessage), findsOneWidget);
      expect(find.text(he.askGuardian(_dana.name)), findsNothing);
    });
  });

  testWidgets('a failure is said, and a second try sends', (tester) async {
    messages.broken = true;
    await openMessage(tester);
    await tap(tester, he.askGuardian(_dana.name));
    await tap(tester, he.askGuardianConfirm);
    expect(find.text(he.sendFailed), findsOneWidget);
    expect(find.text(he.askGuardianQuestion), findsOneWidget);

    messages
      ..broken = false
      ..sent.clear();
    await tap(tester, he.askGuardianConfirm);
    expect(messages.sent, [(_dana.number, _question)]);
    expect(find.text(he.askGuardianQuestion), findsNothing);
  });

  testWidgets('a guardian who was removed meanwhile gets nothing', (
    tester,
  ) async {
    await openMessage(tester);
    await tap(tester, he.askGuardian(_dana.name));
    store.guardian = null;
    await tap(tester, he.askGuardianConfirm);
    expect(messages.sent, isEmpty);
    expect(find.text(he.sendFailed), findsOneWidget);
  });

  testWidgets('a second tap does not send twice', (tester) async {
    messages.slow = Completer();
    await openMessage(tester);
    await tap(tester, he.askGuardian(_dana.name));
    await tester.ensureVisible(find.text(he.askGuardianConfirm));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.askGuardianConfirm));
    await tester.pump();
    await tester.tap(find.text(he.askGuardianConfirm), warnIfMissed: false);
    await tester.pump();
    expect(messages.sent, hasLength(1));
    messages.slow!.complete();
    await tester.pumpAndSettle();
    expect(messages.sent, hasLength(1));
    expect(find.text(he.askGuardianQuestion), findsNothing);
  });
}
