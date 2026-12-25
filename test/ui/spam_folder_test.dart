import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/spam_folder_screen.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';
import 'package:safesms/ui/widgets.dart';

/// Keeps the PIN in memory: widget tests cannot wait for real files.
class _MemoryPinStore implements PinStore {
  String? pin;

  @override
  Future<bool> isSet() async => pin != null;

  @override
  Future<void> set(String pin) async => this.pin = pin;

  @override
  Future<PinCheck> check(String pin) async =>
      pin == this.pin ? PinCheck.correct : PinCheck.wrong;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryHiddenMessages implements HiddenMessages {
  List<BlockedSms> messages = [];
  bool fails = false;

  @override
  Future<List<BlockedSms>> all() async =>
      fails ? throw StateError('unreadable') : messages;

  /// Makes [release] wait, when set.
  Completer<void>? slow;
  int releases = 0;

  @override
  Future<void> release(BlockedSms sms) async {
    releases++;
    await slow?.future;
    if (fails) throw StateError('not saved');
    messages = [...messages]..remove(sms);
  }
}

/// Keeps the trusted senders in memory.
class _MemoryWhitelistStore implements PersonalWhitelistStore {
  final senders = <String>[];

  @override
  File get file => throw UnimplementedError();

  @override
  Future<PersonalWhitelist> read() async =>
      PersonalWhitelist(senders: [...senders]);

  @override
  Future<bool> addSender(String sender) async {
    senders.add(sender);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

BlockedSms _sms(String body, String verdict, {int day = 1}) => BlockedSms(
  sender: '0500000001',
  body: body,
  timestamp: DateTime(2026, 12, day, 9),
  verdict: verdict,
);

void main() {
  const he = Strings.he;
  late _MemoryPinStore pins;
  late _MemoryHiddenMessages hidden;

  setUp(() {
    pins = _MemoryPinStore();
    hidden = _MemoryHiddenMessages()
      ..messages = [
        _sms('older unknown', 'unknown_sender'),
        _sms('see http://shop.example', 'unknown_sender', day: 3),
        _sms('could not be saved', 'save_failed', day: 2),
        _sms('pay http://bad.example', 'malicious'),
        _sms('odd', 'suspicious'),
        _sms('never checked', 'timeout'),
        _sms('crashed', 'error'),
      ];
  });

  Future<void> openFolder(
    WidgetTester tester, {
    Locale locale = const Locale('he'),
    WhitelistController? whitelist,
  }) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        pinStore: pins,
        hiddenMessages: hidden,
        whitelist: whitelist,
        locale: locale,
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
  }

  Future<void> open(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String pin) async {
    await tester.enterText(find.byType(TextField), pin);
    await open(tester, he.pinContinue);
  }

  void expectNoLinks(WidgetTester tester) {
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      text.text.visitChildren((span) {
        expect(span is TextSpan ? span.recognizer : null, isNull);
        return true;
      });
    }
    expect(find.byType(SelectableText), findsNothing);
  }

  testWidgets('unknown senders open without a PIN, newest first', (
    tester,
  ) async {
    await openFolder(tester);
    expect(find.text(he.hiddenCount(3)), findsOneWidget);
    expect(find.text(he.hiddenCount(4)), findsOneWidget);
    expect(find.textContaining('example'), findsNothing);

    await open(tester, he.unknownSenders);
    expect(find.byType(TextField), findsNothing);
    final tops = [
      for (final body in [
        'see http://shop.example',
        'could not be saved',
        'older unknown',
      ])
        tester.getTopLeft(find.text(body)).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(find.text('pay http://bad.example'), findsNothing);
    expect(find.text('never checked'), findsNothing);
    expectNoLinks(tester);
    expect(pins.pin, isNull);

    await open(tester, 'see http://shop.example');
    expect(find.byType(MessageBubble), findsOneWidget);
    expect(find.text('could not be saved'), findsNothing);
    expectNoLinks(tester);
  });

  testWidgets('a hidden picture is mentioned, not shown', (tester) async {
    hidden.messages = [
      BlockedSms(
        sender: '+972500000050',
        body: '',
        timestamp: DateTime(2026, 12, 1),
        verdict: 'unknown_sender',
        mms: 'abc',
        hasFiles: true,
      ),
    ];
    await openFolder(tester);
    await open(tester, he.unknownSenders);
    await open(tester, he.picture);
    expect(find.text(he.hiddenPicture), findsOneWidget);
    // The note keeps clear of the screen's sides.
    final note = tester.getRect(find.byType(MessageBanner));
    final screen = tester.getRect(find.byType(Scaffold).last);
    expect(note.left - screen.left, 16);
    expect(screen.right - note.right, 16);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('blocked messages need the PIN, chosen the first time', (
    tester,
  ) async {
    await openFolder(tester);
    await open(tester, he.blockedAsScam);
    expect(find.text(he.pinChoose), findsOneWidget);
    expect(find.text('pay http://bad.example'), findsNothing);
    await type(tester, '1234');
    await type(tester, '1234');
    expect(pins.pin, '1234');

    for (final body in ['pay http://bad.example', 'odd', 'never checked']) {
      expect(find.text(body), findsOneWidget);
    }
    expect(find.text('older unknown'), findsNothing);
    expectNoLinks(tester);
    await open(tester, 'pay http://bad.example');
    expectNoLinks(tester);
  });

  testWidgets('a wrong PIN shows nothing, and it is asked every time', (
    tester,
  ) async {
    pins.pin = '1234';
    await openFolder(tester);
    await open(tester, he.blockedAsScam);
    await type(tester, '0000');
    expect(find.text(he.pinWrong), findsOneWidget);
    expect(find.text('pay http://bad.example'), findsNothing);
    await type(tester, '1234');
    expect(find.text('pay http://bad.example'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await open(tester, he.blockedAsScam);
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text('pay http://bad.example'), findsNothing);
  });

  testWidgets('a message hidden while the folder is open is in its group', (
    tester,
  ) async {
    pins.pin = '1234';
    await openFolder(tester);
    hidden.messages = [
      ...hidden.messages,
      _sms('fresh unknown', 'unknown_sender', day: 7),
      _sms('fresh scam', 'malicious', day: 7),
    ];
    await open(tester, he.unknownSenders);
    expect(find.text('fresh unknown'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    hidden.messages = [
      ...hidden.messages,
      _sms('scam during the PIN', 'malicious', day: 8),
    ];
    await open(tester, he.blockedAsScam);
    expect(find.text('fresh scam'), findsNothing);
    await type(tester, '1234');
    expect(find.text('fresh scam'), findsOneWidget);
    expect(find.text('scam during the PIN'), findsOneWidget);
  });

  testWidgets('releasing a message of an unknown sender takes one tap', (
    tester,
  ) async {
    await openFolder(tester);
    await open(tester, he.unknownSenders);
    await open(tester, 'older unknown');
    await open(tester, he.releaseMessage);
    expect(find.text(he.releaseQuestion), findsNothing);
    expect(find.text(he.releaseDone), findsOneWidget);
    // Back in the list, without the message.
    expect(find.text('could not be saved'), findsOneWidget);
    expect(find.text('older unknown'), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text(he.hiddenCount(2)), findsOneWidget);
  });

  testWidgets('releasing a blocked message needs the PIN and a yes', (
    tester,
  ) async {
    pins.pin = '1234';
    await openFolder(tester);
    await open(tester, he.blockedAsScam);
    expect(find.text(he.releaseMessage), findsNothing);
    await type(tester, '1234');
    await open(tester, 'never checked');
    await open(tester, he.releaseMessage);
    expect(find.text(he.releaseWarning), findsOneWidget);
    await open(tester, he.cancel);
    expect(hidden.releases, 0);

    await open(tester, he.releaseMessage);
    await open(tester, he.releaseConfirm);
    expect(hidden.releases, 1);
    expect(find.text(he.releaseDone), findsOneWidget);
    expect(find.text('never checked'), findsNothing);
    expect(find.text('odd'), findsOneWidget);
  });

  testWidgets('leaving during a release closes the message, not the PIN', (
    tester,
  ) async {
    pins.pin = '1234';
    await openFolder(tester);
    await open(tester, he.blockedAsScam);
    await type(tester, '1234');
    await open(tester, 'never checked');
    hidden.slow = Completer();
    await open(tester, he.releaseMessage);
    await open(tester, he.releaseConfirm);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    hidden.slow!.complete();
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text(he.pinEnter), findsOneWidget);
    expect(find.text('odd'), findsNothing);

    await type(tester, '1234');
    expect(find.byType(MessageBubble), findsNothing);
    expect(find.text('odd'), findsOneWidget);
    expect(find.text('never checked'), findsNothing);
  });

  testWidgets('a failed release is said, and can be tried again', (
    tester,
  ) async {
    await openFolder(tester);
    await open(tester, he.unknownSenders);
    await open(tester, 'older unknown');
    hidden.fails = true;
    await open(tester, he.releaseMessage);
    expect(find.text(he.releaseFailed), findsOneWidget);
    expect(find.text('older unknown'), findsOneWidget);

    hidden
      ..fails = false
      ..slow = Completer();
    await tester.tap(find.text(he.releaseMessage));
    await tester.pump();
    await tester.tap(find.text(he.releaseMessage));
    expect(hidden.releases, 2);
    hidden.slow!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(MessageBubble), findsNothing);
  });

  testWidgets('the sender of a hidden message can be trusted', (tester) async {
    final store = _MemoryWhitelistStore();
    final controller = WhitelistController(store);
    addTearDown(controller.dispose);
    await tester.runAsync(controller.load);
    await openFolder(tester, whitelist: controller);
    await open(tester, he.unknownSenders);
    await open(tester, 'older unknown');
    await open(tester, he.trustSender);
    await open(tester, he.trustConfirm);
    expect(store.senders, ['0500000001']);
    expect(find.text(he.trustedByYou), findsOneWidget);
    expect(find.text(he.releaseMessage), findsOneWidget);
  });

  testWidgets('says when a group is empty', (tester) async {
    hidden.messages = [];
    await openFolder(tester);
    expect(find.text(he.hiddenCount(0)), findsNWidgets(2));
    await open(tester, he.unknownSenders);
    expect(find.text(he.noHiddenMessages), findsOneWidget);
  });

  testWidgets('says when the messages cannot be read, and tries again', (
    tester,
  ) async {
    hidden.fails = true;
    await openFolder(tester);
    expect(find.text(he.spamFolderFailed), findsOneWidget);
    hidden.fails = false;
    await open(tester, he.tryAgain);
    expect(find.text(he.unknownSenders), findsOneWidget);
  });

  testWidgets('the inbox row opens the folder', (tester) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        pinStore: pins,
        hiddenMessages: hidden,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.spamFolder));
    await tester.pumpAndSettle();
    expect(find.byType(SpamFolderScreen), findsOneWidget);
    expect(find.text(he.unknownSenders), findsOneWidget);
    expect(find.text(he.blockedAsScam), findsOneWidget);
  });

  testWidgets('without a PIN store the inbox has no spam folder row', (
    tester,
  ) async {
    await tester.pumpWidget(
      SafeSmsApp(repository: FakeMessageRepository(), hiddenMessages: hidden),
    );
    await tester.pumpAndSettle();
    expect(find.text(he.spamFolder), findsNothing);
  });

  for (final locale in supportedLanguages) {
    testWidgets('$locale: accessible on a small phone with large text', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openFolder(tester, locale: locale);
      final strings = Strings.forLanguage(locale.languageCode);
      final next = [strings.unknownSenders, 'see http://shop.example', null];
      for (final text in next) {
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        if (text != null) await open(tester, text);
      }
    });
  }
}
