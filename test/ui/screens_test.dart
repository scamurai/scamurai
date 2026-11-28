import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/conversation_screen.dart';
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
    expect(find.text(Strings.he.knownContact), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'מגיעה עוד שעה');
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
}
