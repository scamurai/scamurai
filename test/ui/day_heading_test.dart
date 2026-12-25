import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/widgets.dart';

/// One conversation with the messages the test puts in.
class _Repository extends FakeMessageRepository {
  _Repository(this.all);

  final List<Message> all;

  @override
  Future<List<Message>> conversations() async => [all.last];

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async => before == null ? all : [];

  @override
  Future<String?> contactName(String address) async => null;
}

void main() {
  Message message(String body, DateTime time, {bool mine = false}) => Message(
    id: body,
    address: '0500000001',
    body: body,
    timestamp: time,
    isIncoming: !mine,
  );

  for (final (locale, strings) in [
    (const Locale('he'), Strings.he),
    (const Locale('ar'), Strings.ar),
  ]) {
    testWidgets('each day is written once, above its first message, and the '
        'messages show only the time ($locale)', (tester) async {
      // Tall enough for every message.
      tester.view.physicalSize = const Size(1200, 4000);
      addTearDown(tester.view.reset);
      final now = DateTime.now();
      DateTime at(int daysAgo, int hour) =>
          DateTime(now.year, now.month, now.day - daysAgo, hour, 5);
      final repository = _Repository([
        message('old one', DateTime(2025, 3, 4, 8, 5)),
        message('old two', DateTime(2025, 3, 4, 9, 5), mine: true),
        message('before', at(1, 8)),
        message('now one', at(0, 0)),
        message('now two', at(0, 0), mine: true),
      ]);
      await tester.pumpWidget(
        SafeSmsApp(repository: repository, locale: locale),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('now two'));
      await tester.pumpAndSettle();

      final days = [
        for (final heading in tester.widgetList<Text>(
          find.descendant(
            of: find.byType(DayHeading),
            matching: find.byType(Text),
          ),
        ))
          heading.data,
      ];
      expect(
        days,
        unorderedEquals(['4.3.25', strings.yesterday, strings.today]),
      );
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      expect(top(find.text('4.3.25')), lessThan(top(find.text('old one'))));
      expect(
        top(find.text(strings.yesterday)),
        inExclusiveRange(top(find.text('old two')), top(find.text('before'))),
      );
      expect(
        top(find.text(strings.today)),
        inExclusiveRange(top(find.text('before')), top(find.text('now one'))),
      );
      for (final time in ['08:05', '09:05', '00:05']) {
        expect(find.text(time), findsWidgets, reason: time);
      }
    });
  }

  testWidgets('a screen reader hears the day as a heading', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      SafeSmsApp(
        repository: _Repository([message('hi', DateTime(2025, 3, 4))]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('hi'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('4.3.25')),
      matchesSemantics(label: '4.3.25', isHeader: true),
    );
    handle.dispose();
  });
}
