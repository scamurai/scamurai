import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/strings.dart';

Future<FakeMessageRepository> _pumpApp(WidgetTester tester) async {
  // Tall enough for every sample conversation.
  tester.view.physicalSize = const Size(2400, 2700);
  addTearDown(tester.view.reset);
  final repo = FakeMessageRepository();
  await tester.pumpWidget(SafeSmsApp(repository: repo));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('UI is right-to-left', (tester) async {
    await _pumpApp(tester);
    final context = tester.element(find.text(Strings.he.inboxTitle));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  testWidgets('inbox lists every conversation once', (tester) async {
    await _pumpApp(tester);
    expect(find.text('מיכל'), findsOneWidget);
    expect(find.text('יונתן'), findsOneWidget);
    expect(find.text('רחל'), findsOneWidget);
    expect(find.text('Clinic'), findsOneWidget);
    expect(find.text('+972500000099'), findsOneWidget);
  });

  testWidgets('known contacts and unknown senders each get their label', (
    tester,
  ) async {
    await _pumpApp(tester);
    // Three saved contacts in the fake data: מיכל, יונתן, רחל.
    expect(find.text(Strings.he.knownContact), findsNWidgets(3));
    expect(find.text(Strings.he.unknownSender), findsNWidgets(2));
  });

  testWidgets('no text on the inbox is smaller than 20', (tester) async {
    await _pumpApp(tester);
    for (final element in find.byType(Text).evaluate()) {
      final text = element.widget as Text;
      final style = DefaultTextStyle.of(element).style.merge(text.style);
      expect(
        style.fontSize,
        greaterThanOrEqualTo(20),
        reason: '"${text.data}" is too small',
      );
    }
  });

  testWidgets('tapping a conversation opens it', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('מיכל'));
    await tester.pumpAndSettle();
    expect(find.text('בוקר טוב אמא, איך ישנת?'), findsOneWidget);
    expect(find.text('אל תשכחי לקחת את הכדורים'), findsOneWidget);
    expect(find.byType(ReplyBox), findsOneWidget);
  });

  testWidgets('"send" shows only once something is written', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('רחל'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.send), findsNothing);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(find.text(Strings.he.send), findsNothing);

    await tester.enterText(find.byType(TextField), 'תודה');
    await tester.pump();
    expect(find.text(Strings.he.send), findsOneWidget);
  });

  testWidgets('sending a reply shows it and clears the box', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('רחל'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'תודה רבה!');
    await tester.pump();
    await tester.tap(find.text(Strings.he.send));
    await tester.pumpAndSettle();

    expect(find.text('תודה רבה!'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('a new incoming message appears live in the inbox', (
    tester,
  ) async {
    final repo = await _pumpApp(tester);
    await repo.saveIncoming(
      Message(
        id: 'live-1',
        address: '+972500000123',
        body: 'שלום מהשכנה',
        timestamp: DateTime.now(),
        isIncoming: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('+972500000123'), findsOneWidget);
    expect(find.text('שלום מהשכנה'), findsOneWidget);
  });

  testWidgets('new message: a typed number opens its conversation, and the '
      'screen has no write bar', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();
    expect(find.byType(ReplyBox), findsNothing);

    await tester.enterText(find.byType(TextField), '050-111 2222');
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.he.writeTo));
    await tester.pumpAndSettle();

    expect(find.byType(ReplyBox), findsOneWidget);
    expect(find.text('0501112222'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'היי');
    await tester.pump();
    await tester.tap(find.text(Strings.he.send));
    await tester.pumpAndSettle();
    expect(find.text('היי'), findsOneWidget);
  });

  testWidgets('new message: tapping a contact opens the chat with them', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();

    // Everyone is listed before typing.
    expect(find.text('יונתן'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'רח');
    await tester.pumpAndSettle();
    expect(find.text('יונתן'), findsNothing);

    await tester.tap(find.text('רחל'));
    await tester.pumpAndSettle();
    expect(find.byType(ReplyBox), findsOneWidget);
    expect(find.text('רחל'), findsOneWidget);
    // In the header and above her one message.
    expect(find.text(Strings.he.knownContact), findsNWidgets(2));

    await tester.enterText(find.byType(TextField), 'מגיעה עוד שעה');
    await tester.pump();
    await tester.tap(find.text(Strings.he.send));
    await tester.pumpAndSettle();
    expect(find.text('מגיעה עוד שעה'), findsOneWidget);
  });

  testWidgets('new message: a name with no match says so', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'שושנה');
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.noContactsFound), findsOneWidget);
  });
  testWidgets('an open conversation shows a new message live even when the '
      'number is written +972 instead of 05', (tester) async {
    final repo = FakeMessageRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSafeSmsTheme(),
        home: ConversationScreen(repository: repo, address: '0501234567'),
      ),
    );
    await tester.pumpAndSettle();
    await repo.saveIncoming(
      Message(
        id: 'intl-1',
        address: '+972501234567',
        body: 'הגעתי הביתה',
        timestamp: DateTime.now(),
        isIncoming: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('הגעתי הביתה'), findsOneWidget);
  });
  testWidgets('a sent message that fails is marked "not sent" in place', (
    tester,
  ) async {
    final repo = FakeMessageRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSafeSmsTheme(),
        home: ConversationScreen(repository: repo, address: '+972500000055'),
      ),
    );
    await tester.pumpAndSettle();
    await repo.send('+972500000055', 'אני מאחרת');
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.notSent), findsNothing);

    final sent = (await repo.messages('+972500000055')).single;
    repo.announceChanged(
      Message(
        id: sent.id,
        address: sent.address,
        body: sent.body,
        timestamp: sent.timestamp,
        isIncoming: false,
        failed: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('אני מאחרת'), findsOneWidget);
    expect(find.text(Strings.he.notSent), findsOneWidget);

    // Tapping "send again" resends the same message: no copy, no label.
    await tester.tap(find.text(Strings.he.tryAgain));
    await tester.pumpAndSettle();
    expect(find.text('אני מאחרת'), findsOneWidget);
    expect(find.text(Strings.he.notSent), findsNothing);
    expect(
      (await repo.messages(
        '+972500000055',
      )).where((m) => m.body == 'אני מאחרת'),
      hasLength(1),
    );
  });
  testWidgets('a long conversation opens on the newest page and loads older '
      'messages when scrolling up', (tester) async {
    final repo = FakeMessageRepository();
    final start = DateTime(2026, 1, 1);
    for (var i = 0; i < 150; i++) {
      await repo.saveIncoming(
        Message(
          id: 'long-$i',
          address: '+972500000777',
          body: 'הודעה מספר $i',
          timestamp: start.add(Duration(minutes: i)),
          isIncoming: true,
        ),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSafeSmsTheme(),
        home: ConversationScreen(repository: repo, address: '+972500000777'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('הודעה מספר 149'), findsOneWidget);
    expect(find.text('הודעה מספר 0'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('הודעה מספר 0'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('הודעה מספר 0'), findsOneWidget);
  });
  testWidgets('a new message from a listed sender moves it to the top '
      'without reading the whole SMS store again', (tester) async {
    final repo = _CountingRepository();
    await tester.pumpWidget(SafeSmsApp(repository: repo));
    await tester.pumpAndSettle();
    final reads = repo.conversationReads;
    final last = (await repo.conversations()).last;
    repo.conversationReads = reads;

    await repo.saveIncoming(
      Message(
        id: 'top-1',
        address: last.address,
        body: 'הודעה חדשה למעלה',
        timestamp: DateTime.now(),
        isIncoming: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('הודעה חדשה למעלה'), findsOneWidget);
    expect(repo.conversationReads, reads);
  });

  testWidgets('a released older message does not become the preview or move '
      'its conversation', (tester) async {
    final repo = await _pumpApp(tester);
    final before = tester.getTopLeft(find.text('Clinic')).dy;
    await repo.saveIncoming(
      Message(
        id: 'released',
        address: 'Clinic',
        body: 'released from the spam folder',
        timestamp: DateTime.now().subtract(const Duration(days: 9)),
        isIncoming: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('released from the spam folder'), findsNothing);
    expect(tester.getTopLeft(find.text('Clinic')).dy, before);
  });

  testWidgets('an older inbox load that finishes late does not overwrite a '
      'newer one', (tester) async {
    final repo = _HeldLoadsRepository();
    await tester.pumpWidget(SafeSmsApp(repository: repo));
    await tester.pump();
    expect(repo.held, hasLength(1)); // The first load, still reading.

    // A message from a new sender arrives and starts a second load.
    await repo.saveIncoming(
      Message(
        id: 'late-1',
        address: '+972500000077',
        body: 'הגעתי',
        timestamp: DateTime.now(),
        isIncoming: true,
      ),
    );
    await tester.pump();
    expect(repo.held, hasLength(2));

    // The newer load finishes first, then the older one lands.
    repo.held[1].complete();
    await tester.pumpAndSettle();
    expect(find.text('הגעתי'), findsOneWidget);
    repo.held[0].complete();
    await tester.pumpAndSettle();
    expect(find.text('הגעתי'), findsOneWidget);
    expect(find.text('+972500000077'), findsOneWidget);
  });

  testWidgets('a message that arrives while the inbox is loading is not '
      'lost when that load finishes', (tester) async {
    final repo = _HeldLoadsRepository()..hold = false;
    await tester.pumpWidget(SafeSmsApp(repository: repo));
    await tester.pumpAndSettle();

    // Leaving a chat reloads the inbox; hold that load.
    await tester.tap(find.text('רחל'));
    await tester.pumpAndSettle();
    repo.hold = true;
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(repo.held, hasLength(1));

    // A listed sender writes while the load is still reading.
    await repo.saveIncoming(
      Message(
        id: 'late-2',
        address: '+972500000001',
        body: 'אני בדרך',
        timestamp: DateTime.now(),
        isIncoming: true,
        contactName: 'מיכל',
      ),
    );
    await tester.pump();
    expect(find.text('אני בדרך'), findsOneWidget);

    // The load that started before the message lands: the preview stays.
    for (final gate in List.of(repo.held)) {
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('אני בדרך'), findsOneWidget);
    }
  });
}

class _CountingRepository extends FakeMessageRepository {
  int conversationReads = 0;

  @override
  Future<List<Message>> conversations() {
    conversationReads++;
    return super.conversations();
  }
}

/// A repository whose inbox reads wait until the test lets them finish, in
/// any order. Each read takes its snapshot when it is asked for, like a
/// real read that started before a later message was stored.
class _HeldLoadsRepository extends FakeMessageRepository {
  /// Reads that were asked for and not finished yet, oldest first.
  final held = <Completer<void>>[];

  /// When false, reads finish at once.
  bool hold = true;

  @override
  Future<List<Message>> conversations() async {
    final snapshot = await super.conversations();
    if (hold) {
      final gate = Completer<void>();
      held.add(gate);
      await gate.future;
    }
    return snapshot;
  }
}
