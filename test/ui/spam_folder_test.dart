import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/spam_folder_screen.dart';
import 'package:safesms/ui/strings.dart';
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
  }) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: FakeMessageRepository(),
        pinStore: pins,
        hiddenMessages: hidden,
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
