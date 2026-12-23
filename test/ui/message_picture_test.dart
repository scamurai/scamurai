import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';

import '../sms/mms_test_data.dart';

const _sender = '+972500000077';

void main() {
  Message message({
    String body = '',
    List<String> pictures = const ['1'],
    bool hasOtherFile = false,
  }) => Message(
    id: 'mms-1',
    address: _sender,
    body: body,
    timestamp: DateTime.now(),
    isIncoming: true,
    pictures: pictures,
    hasOtherFile: hasOtherFile,
  );

  Future<void> open(WidgetTester tester, Message message) async {
    final repository = _Pictures();
    await tester.pumpWidget(SafeSmsApp(repository: repository));
    await tester.pumpAndSettle();
    // Arrives while the inbox is open.
    await repository.saveIncoming(message);
    await tester.pumpAndSettle();
  }

  /// Decoding a picture needs real time.
  Future<void> openConversation(WidgetTester tester) async {
    await tester.tap(find.text(_sender));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a picture shows in the conversation, with words for it', (
    tester,
  ) async {
    await open(tester, message());
    expect(find.text(Strings.he.picture), findsOneWidget);

    await openConversation(tester);
    expect(find.byType(RawImage), findsOneWidget);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    expect(find.bySemanticsLabel(Strings.he.picture), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the text shows under the picture', (tester) async {
    await open(tester, message(body: 'הנכדים'));
    expect(find.text('הנכדים'), findsOneWidget);
    await openConversation(tester);
    expect(find.byType(RawImage), findsOneWidget);
    expect(find.text('הנכדים'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('הנכדים')).dy,
      greaterThan(tester.getBottomLeft(find.byType(RawImage)).dy),
    );
  });

  testWidgets('a picture that is gone says so', (tester) async {
    await open(tester, message(pictures: const ['gone']));
    await openConversation(tester);
    expect(find.text(Strings.he.pictureFailed), findsOneWidget);
  });

  testWidgets('a video is mentioned', (tester) async {
    await open(tester, message(pictures: const [], hasOtherFile: true));
    await openConversation(tester);
    expect(find.text(Strings.he.otherFile), findsOneWidget);
  });
}

class _Pictures extends FakeMessageRepository {
  @override
  Future<Uint8List?> picture(String id) async => id == '1' ? onePixel : null;
}
