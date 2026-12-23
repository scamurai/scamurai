import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sender_trust.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/blocked_senders.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/website_report.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/pin_gate.dart';
import 'package:safesms/ui/report_button.dart';
import 'package:safesms/ui/spam_folder_screen.dart';
import 'package:safesms/ui/strings.dart';

/// Keeps what would be sent.
class _Reporter implements WebsiteReporter {
  final sent = <List<String>>[];
  bool fails = false;

  @override
  Duration get timeout => Duration.zero;

  @override
  Future<void> send(List<String> websites) async {
    if (fails) throw const SocketException('offline');
    sent.add(websites);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Keeps the blocked senders in memory.
class _MemoryStore implements BlockedSendersStore {
  final keys = <String>{};
  bool fails = false;

  @override
  File get file => throw UnimplementedError();

  @override
  Set<String> read() => {...keys};

  @override
  void block(String sender) {
    if (fails) throw const FileSystemException('disk');
    keys.add(senderKey(sender));
  }

  @override
  void unblock(String sender) => keys.remove(senderKey(sender));
}

class _OneHiddenMessage implements HiddenMessages {
  _OneHiddenMessage(this.body);

  final String body;

  @override
  Future<List<BlockedSms>> all() async => [
    BlockedSms(
      sender: _address,
      body: body,
      timestamp: DateTime(2026, 12),
      verdict: 'unknown_sender',
    ),
  ];

  @override
  Future<void> release(BlockedSms sms) async {}
}

const _address = '+972500000888';
const _link = 'pay at https://bad.example/secret-path?id=7';

void main() {
  const he = Strings.he;
  late _Reporter reporter;
  late _MemoryStore store;

  setUp(() {
    reporter = _Reporter();
    store = _MemoryStore();
  });

  Future<void> show(
    WidgetTester tester,
    Widget Function(MessageRepository) screen, {
    List<String> messages = const [],
    String? contactName,
    Locale locale = const Locale('he'),
  }) async {
    final controller = ReportController(reporter, store);
    addTearDown(controller.dispose);
    final repository = FakeMessageRepository();
    for (final (i, body) in messages.indexed) {
      await repository.saveIncoming(
        Message(
          id: 'm$i',
          address: _address,
          body: body,
          timestamp: DateTime(2026, 12, 1, 9, i),
          isIncoming: true,
          contactName: contactName,
        ),
      );
    }
    await tester.pumpWidget(
      SafeSmsApp(repository: repository, reports: controller, locale: locale),
    );
    await tester.pumpAndSettle();
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute<void>(builder: (_) => screen(repository))),
    );
    await tester.pumpAndSettle();
  }

  Future<void> showConversation(
    WidgetTester tester,
    List<String> messages, {
    String? contactName,
    Locale locale = const Locale('he'),
  }) => show(
    tester,
    (repository) => ConversationScreen(
      repository: repository,
      address: _address,
      contactName: contactName,
    ),
    messages: messages,
    contactName: contactName,
    locale: locale,
  );

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('sends only the website name, after the question', (
    tester,
  ) async {
    await showConversation(tester, [_link]);
    await tap(tester, he.reportMessage);
    expect(
      find.textContaining('שם האתר יישלח לצוות SafeSMS:\n\u2066bad.example'),
      findsOneWidget,
    );
    await tap(tester, he.cancel);
    expect(reporter.sent, isEmpty);

    await tap(tester, he.reportMessage);
    await tap(tester, he.reportConfirm);
    expect(reporter.sent, [
      ['bad.example'],
    ]);
    expect(find.text(he.reportDone), findsOneWidget);
    expect(store.keys, isEmpty);
  });

  testWidgets('says when the report could not be sent', (tester) async {
    reporter.fails = true;
    await showConversation(tester, [_link]);
    await tap(tester, he.reportMessage);
    await tap(tester, he.reportConfirm);
    expect(find.text(he.reportFailed), findsOneWidget);
    expect(find.text(he.reportDone), findsNothing);
  });

  testWidgets('without a link it blocks the sender and sends nothing', (
    tester,
  ) async {
    await showConversation(tester, ['give me money']);
    await tap(tester, he.reportMessage);
    expect(find.text(he.blockExplanation), findsOneWidget);
    await tap(tester, he.blockConfirm);
    expect(store.keys, {senderKey(_address)});
    expect(reporter.sent, isEmpty);
    expect(find.text(he.senderBlocked), findsOneWidget);
    expect(find.text(he.reportMessage), findsNothing);

    await tap(tester, he.unblockSender);
    expect(store.keys, isEmpty);
    expect(find.text(he.senderBlocked), findsNothing);
    expect(find.text(he.reportMessage), findsOneWidget);
  });

  testWidgets('an email or an unreadable link blocks and sends nothing', (
    tester,
  ) async {
    for (final body in [
      'dana.cohen#work@example.com',
      'https://[::1]/?a=priv.example.com',
      'пример.рф/?mail=john.smith.com',
      '"dana.cohen work"@example.com',
      'dana.cohen#work@[192.0.2.1]',
      'נתב?name=dana.cohen',
    ]) {
      store.keys.clear();
      await tester.pumpWidget(const SizedBox());
      await showConversation(tester, [body]);
      await tap(tester, he.reportMessage);
      await tap(tester, he.blockConfirm);
      expect(store.keys, {senderKey(_address)}, reason: body);
    }
    expect(reporter.sent, isEmpty);
  });

  testWidgets('a link with an impossible port is shown and reported', (
    tester,
  ) async {
    const body = 'https://example.org:11111111111111111111111/x,dana.cohen';
    await showConversation(tester, [body]);
    expect(tester.takeException(), isNull);
    expect(find.text(body), findsOneWidget);
    await tap(tester, he.reportMessage);
    await tap(tester, he.reportConfirm);
    expect(reporter.sent, [
      ['example.org'],
    ]);
  });

  testWidgets('says when the block could not be saved', (tester) async {
    store.fails = true;
    await showConversation(tester, ['give me money']);
    await tap(tester, he.reportMessage);
    await tap(tester, he.blockConfirm);
    expect(find.text(he.blockFailed), findsOneWidget);
    expect(find.text(he.senderBlocked), findsNothing);
  });

  testWidgets('a tap opens the button of any received message', (tester) async {
    await showConversation(tester, [_link, 'hello']);
    // At first only the newest message has it.
    expect(find.text(he.reportMessage), findsOneWidget);
    await tap(tester, _link);
    expect(find.text(he.reportMessage), findsNWidgets(2));
    // The list is reversed: the newest message is built first.
    await tester.tap(find.text(he.reportMessage).last);
    await tester.pumpAndSettle();
    await tap(tester, he.reportConfirm);
    expect(reporter.sent, [
      ['bad.example'],
    ]);
  });

  testWidgets("a contact's message shows it only after a tap", (tester) async {
    await showConversation(tester, ['hello'], contactName: 'מיכל');
    expect(find.text(he.reportMessage), findsNothing);
    await tap(tester, 'hello');
    expect(find.text(he.reportMessage), findsOneWidget);
  });

  testWidgets('a hidden message can be reported too', (tester) async {
    await show(
      tester,
      (_) => PinScope(
        store: const _NoPin(),
        child: SpamFolderScreen(messages: _OneHiddenMessage(_link)),
      ),
    );
    await tap(tester, he.unknownSenders);
    await tap(tester, _link);
    await tap(tester, he.reportMessage);
    await tap(tester, he.reportConfirm);
    expect(reporter.sent, [
      ['bad.example'],
    ]);
  });

  testWidgets('fits a small phone with the largest text, in Arabic', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await showConversation(tester, [
      'give me money',
    ], locale: const Locale('ar'));
    await tap(tester, Strings.ar.reportMessage);
    await tap(tester, Strings.ar.blockConfirm);
    expect(find.text(Strings.ar.unblockSender), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('meets the tap target guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await showConversation(tester, [_link, 'hello']);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });
}

class _NoPin implements PinStore {
  const _NoPin();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
