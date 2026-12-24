import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/scam_link_warning.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/widgets.dart';

const _scam = 'look https://il-post-delivery.example/a';

/// Only the messages the test puts in.
class _Repository extends FakeMessageRepository {
  final all = <Message>[];

  /// What the phone's contacts answer for a message without a name.
  String? savedName;

  /// Every picture.
  Uint8List? bytes;

  @override
  Future<Uint8List?> picture(String id) async => bytes;

  @override
  Future<List<Message>> conversations() async =>
      {for (final m in all) m.address: m}.values.toList();

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async => [
    for (final m in all)
      if (m.address == address && before == null) m,
  ];

  @override
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  }) async => [
    for (final m in all)
      if (m.body.contains(text)) m,
  ];

  @override
  Future<String?> contactName(String address) async => savedName;
}

void main() {
  late _Repository repository;
  var minute = 0;

  Message message(String body, {String? name = 'מיכל', bool mine = false}) =>
      Message(
        id: '${minute++}',
        address: '0501111111',
        body: body,
        timestamp: DateTime(2026, 12, 23, 9, minute),
        isIncoming: !mine,
        contactName: name,
      );

  Future<void> pump(WidgetTester tester, {Locale? locale}) async {
    final controller = ScamWebsitesController();
    addTearDown(controller.dispose);
    await tester.runAsync(controller.load);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: repository,
        scamWebsites: controller,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inside(Finder place, Finder what) =>
      find.descendant(of: place, matching: what);

  Finder row(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(TappableRow));

  Finder received(String text) => find.ancestor(
    of: find.text(text),
    matching: find.byKey(const ValueKey('received')),
  );

  setUp(() => repository = _Repository());

  for (final (locale, strings) in [
    (const Locale('he'), Strings.he),
    (const Locale('ar'), Strings.ar),
  ]) {
    testWidgets("a contact's scam link has a warning instead of the label, in "
        'the inbox, the conversation and the search (${locale.languageCode})', (
      tester,
    ) async {
      repository.all.addAll([message('hello'), message(_scam)]);
      await pump(tester, locale: locale);
      expect(
        inside(row(_scam), find.text(strings.scamLinkLabel)),
        findsOneWidget,
      );
      expect(inside(row(_scam), find.byType(TrustLabel)), findsNothing);

      await tester.tap(find.text(_scam));
      await tester.pumpAndSettle();
      expect(
        inside(received(_scam), find.text(strings.scamLinkWarning)),
        findsOneWidget,
      );
      expect(inside(received(_scam), find.byType(TrustLabel)), findsNothing);
      // Another message of the same contact, and the name at the top.
      expect(
        inside(received('hello'), find.text(strings.knownContact)),
        findsOneWidget,
      );
      expect(find.text(strings.knownContact), findsNWidgets(2));

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'look');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final hit = find.byType(TappableRow).last;
      expect(inside(hit, find.text(strings.scamLinkLabel)), findsOneWidget);
      expect(inside(hit, find.byType(TrustLabel)), findsNothing);
    });
  }

  testWidgets('warns also when only the phone knows the contact', (
    tester,
  ) async {
    repository
      ..savedName = 'מיכל'
      ..all.add(message(_scam, name: null));
    await pump(tester);
    await tester.tap(find.text(_scam));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.scamLinkWarning), findsOneWidget);
  });

  const endless = 'https://news.example:99999999999999999999999/a';
  for (final text in ['$_scam $endless', '$endless $_scam']) {
    testWidgets('a link that cannot be read does not hide the warning: $text', (
      tester,
    ) async {
      repository.all.add(message(text));
      await pump(tester);
      expect(
        inside(row(text), find.text(Strings.he.scamLinkLabel)),
        findsOneWidget,
      );
      expect(inside(row(text), find.byType(TrustLabel)), findsNothing);
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      expect(
        inside(received(text), find.text(Strings.he.scamLinkWarning)),
        findsOneWidget,
      );
      expect(inside(received(text), find.byType(TrustLabel)), findsNothing);
    });
  }

  testWidgets('only a link that cannot be read: no warning and no crash', (
    tester,
  ) async {
    repository.all.add(message(endless));
    await pump(tester);
    await tester.tap(find.text(endless));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(Strings.he.scamLinkWarning), findsNothing);
  });

  testWidgets('no warning on other links or on what the user sent', (
    tester,
  ) async {
    repository.all.addAll([
      message('see https://news.example/a'),
      message(_scam, mine: true),
    ]);
    await pump(tester);
    expect(find.text(Strings.he.scamLinkLabel), findsNothing);
    expect(find.text(Strings.he.knownContact), findsOneWidget);
    await tester.tap(find.textContaining(_scam));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.scamLinkWarning), findsNothing);
  });

  testWidgets('a screen reader hears the warning with the message', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    repository.all.add(message(_scam));
    await pump(tester);
    expect(
      tester.getSemantics(row(_scam)).getSemanticsData().label,
      contains(Strings.he.scamLinkLabel),
    );
    await tester.tap(find.text(_scam));
    await tester.pumpAndSettle();
    final heard = tester.getSemantics(received(_scam)).getSemanticsData().label;
    expect(heard, contains(Strings.he.scamLinkWarning));
    expect(heard, contains(_scam));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('is on the screen with the link when a conversation with a '
      'tall picture opens', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repository.bytes = await tester.runAsync(() => _picture(400, 1200));
    for (final (id, body) in [('mms-1', 'hello'), ('mms-2', _scam)]) {
      repository.all.add(
        Message(
          id: id,
          address: '0501111111',
          body: body,
          timestamp: DateTime(2026, 12, 23, 9, minute++),
          isIncoming: true,
          contactName: 'מיכל',
          pictures: [id],
        ),
      );
    }
    await pump(tester);
    await tester.tap(find.text(_scam));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);

    final warning = find.ancestor(
      of: find.text(Strings.he.scamLinkWarning),
      matching: find.byType(MessageBanner),
    );
    final image = inside(received(_scam), find.byType(RawImage));
    expect(tester.getSize(image).height, greaterThan(300));
    expect(
      tester.getTopLeft(warning).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(image).dy),
    );
    expect(
      tester.getBottomLeft(warning).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.text(_scam)).dy),
    );
    expect(warning.hitTestable(), findsOneWidget);
    expect(inside(received(_scam), find.byType(TrustLabel)), findsNothing);
  });

  testWidgets('fits a small screen with the largest text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    repository.all.add(message(_scam));
    await pump(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(_scam));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(Strings.he.scamLinkWarning), findsOneWidget);
  });
}

/// A blue PNG.
Future<Uint8List> _picture(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
