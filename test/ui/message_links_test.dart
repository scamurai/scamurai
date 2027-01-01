import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/message_links.dart';
import 'package:safesms/ui/mini_browser_screen.dart';
import 'package:safesms/ui/scam_link_warning.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/widgets.dart';

const _link = 'https://news.example/a?b=1#c';

/// One conversation with one message.
class _Repository extends FakeMessageRepository {
  _Repository(this.message);

  final Message message;

  /// More messages that the phone keeps in the same conversation.
  final others = <Message>[];

  /// Set when the contact is deleted.
  bool deleted = false;

  @override
  Future<List<Message>> conversations() async => [message];

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async => before == null ? [message, ...others] : [];

  @override
  Future<String?> contactName(String address) async =>
      deleted ? null : message.contactName;
}

/// The phone's contacts, which can change.
class _Contacts implements ContactsRepository {
  var all = <Contact>[];

  @override
  Future<List<Contact>> search(String query) async => all;
}

/// A list of scam websites that can grow while the app is open.
class _Scams extends ScamWebsitesController {
  final added = <String>{};

  @override
  bool isLinkedIn(String text) =>
      added.any(text.contains) || super.isLinkedIn(text);
}

void main() {
  const channel = MethodChannel('safesms/links');
  final opened = <String>[];
  late _Contacts contacts;
  late _Scams scams;
  late _Repository repository;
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
    String address = '0501111111',
    String? saved,
    List<Message> others = const [],
    Locale locale = const Locale('he'),
  }) async {
    contacts = _Contacts();
    if (name != null) {
      contacts.all = [Contact(name: name, number: saved ?? address)];
    }
    scams = _Scams();
    addTearDown(scams.dispose);
    if (listLoaded) await tester.runAsync(scams.load);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: repository = _Repository(
          Message(
            id: '1',
            address: address,
            body: body,
            timestamp: DateTime(2026, 12, 23, 9),
            isIncoming: !mine,
            contactName: name,
          ),
        )..others.addAll(others),
        contacts: contacts,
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

  Future<void> tapAndAgree(
    WidgetTester tester, {
    void Function()? meanwhile,
  }) async {
    await tester.tapOnText(find.textRange.ofSubstring(_link));
    await tester.pumpAndSettle();
    meanwhile?.call();
    await tester.tap(find.text(Strings.he.openLinkConfirm));
    await tester.pumpAndSettle();
  }

  testWidgets('a contact saved with another spelling of the number', (
    tester,
  ) async {
    await open(tester, _link, address: '+972501111111', saved: '050-111 1111');
    await tapAndAgree(tester);
    expect(opened, [_link]);
  });

  testWidgets("a number abroad that ends like a contact does not open the "
      "phone's browser, also under the name of the contact", (tester) async {
    Message abroad(String id) => Message(
      id: id,
      address: '+16500002191',
      body: 'https://other.example/$id',
      timestamp: DateTime(2026, 12, 23, 10),
      isIncoming: true,
    );
    await open(
      tester,
      _link,
      address: '+972500002191',
      saved: '0500002191',
      others: [abroad('stored')],
    );
    const stored = 'https://other.example/stored';
    expect(links(tester), unorderedEquals([_link, stored]));
    await tester.tapOnText(find.textRange.ofSubstring(stored));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.openLinkInside), findsOneWidget);
    await tester.tap(find.text(Strings.he.cancel));
    await tester.pumpAndSettle();
    // Another that arrives now is not shown in this conversation at all.
    await repository.saveIncoming(abroad('new'));
    await tester.pumpAndSettle();
    expect(find.textContaining('other.example/new'), findsNothing);
  });

  testWidgets('after deleting the contact the link opens inside the app', (
    tester,
  ) async {
    await open(tester, _link);
    expect(find.text(Strings.he.knownContact), findsOneWidget);
    contacts.all = [];
    repository.deleted = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.knownContact), findsNothing);
    await tester.tapOnText(find.textRange.ofSubstring(_link));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.openLinkInside), findsOneWidget);
  });

  testWidgets('a website that becomes a known scam during the question does '
      'not open', (tester) async {
    await open(tester, _link);
    await tapAndAgree(tester, meanwhile: () => scams.added.add('news.example'));
    expect(opened, isEmpty);
    expect(find.text(Strings.he.openLinkStopped), findsOneWidget);
  });

  testWidgets('a contact deleted during the question does not open', (
    tester,
  ) async {
    await open(tester, _link);
    await tapAndAgree(tester, meanwhile: () => contacts.all = []);
    expect(opened, isEmpty);
    expect(find.text(Strings.he.openLinkStopped), findsOneWidget);
  });

  testWidgets('says that a short link can lead anywhere', (tester) async {
    await open(tester, 'https://bit.ly/abc');
    await tester.tapOnText(find.textRange.ofSubstring('https://bit.ly/abc'));
    await tester.pumpAndSettle();
    expect(find.text('bit.ly'), findsOneWidget);
    expect(find.text(Strings.he.openLinkUnknown), findsOneWidget);
  });

  testWidgets("a link of an unknown sender does not go to the phone's "
      'browser', (tester) async {
    await open(tester, _link, name: null);
    await tester.tapOnText(find.textRange.ofSubstring(_link));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.he.openLinkConfirm));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(opened, isEmpty);
    expect(find.byType(MiniBrowserScreen), findsOneWidget);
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
      'https://%78n--pple-43d.example/a',
      'https://news.example/a،https://xn--pple-43d.example/a',
      'https://news.example/a https://%78n--pple-43d.example/a',
      // Where does it end?
      'https://news.example/a?to=one,foo.example/b',
      'https://news.example/a?id=123,456&lang=he',
      'https://news.example/a;https://foo.example/b',
      'https://news.example/a_(b)',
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
