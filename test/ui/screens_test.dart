import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/strings.dart';

Future<FakeMessageRepository> _pumpApp(WidgetTester tester) async {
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

  testWidgets('known contacts get the label, unknown senders do not', (
    tester,
  ) async {
    await _pumpApp(tester);
    // Three saved contacts in the fake data: מיכל, יונתן, רחל.
    expect(find.text(Strings.he.knownContact), findsNWidgets(3));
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
    expect(find.text(Strings.he.send), findsOneWidget);
  });

  testWidgets('sending a reply shows it and clears the box', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('רחל'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'תודה רבה!');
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

  testWidgets('new message: send to a number opens its conversation', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '050-111 2222');
    await tester.enterText(find.byType(TextField).last, 'היי');
    await tester.tap(find.text(Strings.he.send));
    await tester.pumpAndSettle();

    expect(find.text('0501112222'), findsOneWidget);
    expect(find.text('היי'), findsOneWidget);
  });

  testWidgets('new message without a number asks for one', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'היי');
    await tester.tap(find.text(Strings.he.send));
    await tester.pumpAndSettle();

    expect(find.text(Strings.he.numberMissing), findsOneWidget);
  });

  testWidgets('new message: search a name, pick the contact, send', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();

    // Everyone is listed before typing.
    expect(find.text('יונתן'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'רח');
    await tester.pumpAndSettle();
    expect(find.text('יונתן'), findsNothing);

    await tester.tap(find.text('רחל'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'מגיעה עוד שעה');
    await tester.tap(find.text(Strings.he.send));
    await tester.pumpAndSettle();

    expect(find.text('רחל'), findsOneWidget);
    expect(find.text(Strings.he.knownContact), findsOneWidget);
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
}

class _CountingRepository extends FakeMessageRepository {
  int conversationReads = 0;

  @override
  Future<List<Message>> conversations() {
    conversationReads++;
    return super.conversations();
  }
}
