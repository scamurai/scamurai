import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/message_links.dart';
import 'package:safesms/ui/scam_link_warning.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/widgets.dart';

const _link = 'https://news.example/a?b=1#c';

/// One conversation with one message.
class _Repository extends FakeMessageRepository {
  _Repository(this.message);

  final Message message;

  @override
  Future<List<Message>> conversations() async => [message];

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async => before == null ? [message] : [];

  @override
  Future<String?> contactName(String address) async => message.contactName;
}

void main() {
  const channel = MethodChannel('safesms/links');
  final opened = <String>[];
  var works = true;

  setUp(() {
    opened.clear();
    works = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          opened.add((call.arguments as Map)['url'] as String);
          return works;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  Future<void> open(
    WidgetTester tester,
    String body, {
    String? name = 'מיכל',
    bool mine = false,
    bool listLoaded = true,
    Locale locale = const Locale('he'),
  }) async {
    final scams = ScamWebsitesController();
    addTearDown(scams.dispose);
    if (listLoaded) await tester.runAsync(scams.load);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: _Repository(
          Message(
            id: '1',
            address: '0501111111',
            body: body,
            timestamp: DateTime(2026, 12, 23, 9),
            isIncoming: !mine,
            contactName: name,
          ),
        ),
        scamWebsites: scams,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TappableRow).last);
    await tester.pumpAndSettle();
  }

  /// The text of each part of the message that can be tapped.
  List<String> links(WidgetTester tester) {
    final found = <String>[];
    for (final text in tester.widgetList<RichText>(
      find.descendant(
        of: find.byType(MessageBubble),
        matching: find.byType(RichText),
      ),
    )) {
      text.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
          found.add(span.text!);
        }
        return true;
      });
    }
    return found;
  }

  for (final (locale, strings) in [
    (const Locale('he'), Strings.he),
    (const Locale('ar'), Strings.ar),
  ]) {
    testWidgets("a contact's link shows the website and opens only after a "
        'yes ($locale)', (tester) async {
      await open(tester, 'look $_link.', locale: locale);
      expect(links(tester), [_link]);

      await tester.tapOnText(find.textRange.ofSubstring(_link));
      await tester.pumpAndSettle();
      expect(find.text(strings.openLinkQuestion), findsOneWidget);
      expect(find.text('news.example'), findsOneWidget);
      expect(find.text(strings.openLinkUnknown), findsNothing);
      await tester.tap(find.text(strings.cancel));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);

      await tester.tapOnText(find.textRange.ofSubstring(_link));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.openLinkConfirm));
      await tester.pumpAndSettle();
      expect(opened, [_link]);
    });
  }

  testWidgets('says when nothing could open the website', (tester) async {
    works = false;
    await open(tester, _link);
    await tester.tapOnText(find.textRange.ofSubstring(_link));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.he.openLinkConfirm));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.openLinkFailed), findsOneWidget);
  });

  testWidgets('says that a short link can lead anywhere', (tester) async {
    await open(tester, 'https://bit.ly/abc');
    await tester.tapOnText(find.textRange.ofSubstring('https://bit.ly/abc'));
    await tester.pumpAndSettle();
    expect(find.text('bit.ly'), findsOneWidget);
    expect(find.text(Strings.he.openLinkUnknown), findsOneWidget);
  });

  testWidgets('a link of an unknown sender is plain text', (tester) async {
    await open(tester, _link, name: null);
    expect(links(tester), isEmpty);
  });

  testWidgets("the user's own link is plain text", (tester) async {
    await open(tester, _link, mine: true);
    expect(links(tester), isEmpty);
  });

  testWidgets('no link opens before the scam list is loaded', (tester) async {
    await open(tester, _link, listLoaded: false);
    expect(links(tester), isEmpty);
  });

  testWidgets('no link opens in a message with a known scam website', (
    tester,
  ) async {
    await open(tester, '$_link https://il-post-delivery.example/a');
    expect(find.text(Strings.he.scamLinkWarning), findsOneWidget);
    expect(links(tester), isEmpty);
  });

  testWidgets('a screen reader finds the link by itself', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, 'look $_link');
    final link = find.semantics.byLabel(_link).evaluate().single;
    expect(link, isSemantics(isLink: true, hasTapAction: true));
    expect(link.isMergedIntoParent, isFalse);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('the question fits a small phone with large text', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const long = 'https://bank.co.il.a-very-long-name-of-a-website.example/';
    await open(tester, long);
    await tester.tapOnText(find.textRange.ofSubstring('website'));
    await tester.pumpAndSettle();
    expect(find.text(Uri.parse(long).host), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('readableLinks', () {
    List<String> read(String text) => [
      for (final link in readableLinks(text))
        '${text.substring(link.start, link.end)} > ${link.uri}',
    ];

    test('finds the link and leaves the sentence around it', () {
      expect(read('see www.gov.il/a, or (https://a.example/b).'), [
        'www.gov.il/a > https://www.gov.il/a',
        'https://a.example/b > https://a.example/b',
      ]);
      expect(read('אתר: gov.il!'), ['gov.il > https://gov.il']);
    });

    for (final text in [
      'no link here',
      'mail me at dana@news.example',
      // Goes to evil.example.
      'https://bank.example@evil.example/a',
      r'https://evil.example\@bank.example/a',
      // Letters that look like others.
      'https://xn--pple-43d.example/a',
      'https://пример.рф $_link',
      'https://10.0.0.1/a',
      'https://news.example:99999999999999999999999/a',
      'javascript:alert(1)',
      'intent://news.example/#Intent;end',
    ]) {
      test('opens nothing in: $text', () => expect(read(text), isEmpty));
    }
  });
}
