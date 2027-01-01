// A message from an earlier year has the longest date, such as 23.12.26. It
// must leave room for the name on a small phone with the largest text,
// whatever day the tests run on.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/widgets.dart';

class _OneMessage extends FakeMessageRepository {
  _OneMessage(this.message);

  final Message message;

  @override
  Future<List<Message>> conversations() async => [message];

  @override
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  }) async => [message];
}

void main() {
  const sender = '+972500000777';
  final old = Message(
    id: 'old',
    address: sender,
    body: 'an old message',
    timestamp: DateTime(2020, 12, 23, 9),
    isIncoming: true,
  );

  for (final width in [320.0, 360.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('inbox and search at $width, text $scale', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 640);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(SafeSmsApp(repository: _OneMessage(old)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('23.12.20'), findsOneWidget);
        if (scale == 2) {
          final name = tester.getRect(find.byType(SenderName));
          final date = tester.getRect(find.text('23.12.20'));
          expect(date.top, greaterThanOrEqualTo(name.bottom));
        }

        await tester.tap(find.byType(SearchPill));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'old message');
        await tester.pumpAndSettle();
        expect(find.text('23.12.20'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
