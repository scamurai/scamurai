// Links of unknown senders open in the mini browser (issue #234). The page
// itself is Android's; here a stand-in reports what it would.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/blocked_senders.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/release_hidden_sms.dart';
import 'package:safesms/sms/website_report.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/message_links.dart';
import 'package:safesms/ui/mini_browser_screen.dart';
import 'package:safesms/ui/report_button.dart';
import 'package:safesms/ui/scam_link_warning.dart';
import 'package:safesms/ui/spam_folder_screen.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/whitelist_scope.dart';
import 'package:safesms/ui/widgets.dart';

const _link = 'https://news.example/a?b=1#c';
const _sender = '0509999999';
final _time = DateTime(2026, 12, 23, 9);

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
  Future<String?> contactName(String address) async => null;
}

class _Released implements ReleasedMessages {
  _Released({this.scams = const {}, this.fails = false});

  Set<String> scams;
  final bool fails;

  @override
  Future<Set<String>> readScams() async =>
      fails ? throw const FileSystemException('unreadable') : scams;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Pins implements PinStore {
  @override
  Future<bool> isSet() async => true;

  @override
  Future<PinCheck> check(String pin) async => PinCheck.correct;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Hidden implements HiddenMessages {
  _Hidden(this.messages);

  final List<BlockedSms> messages;

  @override
  Future<List<BlockedSms>> all() async => messages;

  @override
  Future<void> release(BlockedSms sms) async {}
}

class _Trusted implements PersonalWhitelistStore {
  @override
  Future<PersonalWhitelist> read() async =>
      const PersonalWhitelist(websites: ['trusted.example']);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The phone's list of scam websites.
class _ScamList extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(utf8.encode('["scam.example"]'));
}

/// Stands for `MiniBrowser.kt`.
class _Page {
  _Page(this.tester) {
    messenger
      ..setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
        if (call.method == 'create') {
          id = (call.arguments as Map)['id'] as int;
          messenger.setMockMethodCallHandler(_channel, (call) async {
            calls.add(call);
            return call.method == 'back' ? canGoBack : null;
          });
          return 0;
        }
        if (call.method == 'resize') return {'width': 1.0, 'height': 1.0};
        if (call.method == 'dispose') disposed = true;
        return null;
      })
      ..setMockMethodCallHandler(const MethodChannel('safesms/links'), (
        call,
      ) async {
        phoneBrowser.add((call.arguments as Map)['url'] as String);
        return true;
      });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(SystemChannels.platform_views, null)
        ..setMockMethodCallHandler(const MethodChannel('safesms/links'), null);
    });
  }

  final WidgetTester tester;
  TestDefaultBinaryMessenger get messenger =>
      tester.binding.defaultBinaryMessenger;
  int? id;
  bool disposed = false;
  bool canGoBack = false;
  final calls = <MethodCall>[];
  final phoneBrowser = <String>[];

  MethodChannel get _channel => MethodChannel('safesms/browser/$id');

  /// The links this screen was asked to open.
  List<Object?> get opened => [
    for (final call in calls)
      if (call.method == 'open') (call.arguments as Map)['url'],
  ];

  /// What Android would say, and the answer of the screen.
  Future<Object?> say(String method, [Object? argument]) async {
    Object? answer;
    await messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(MethodCall(method, argument)),
      (data) => answer = _channel.codec.decodeEnvelope(data!),
    );
    await tester.pump();
    return answer;
  }
}

void main() {
  const he = Strings.he;

  Message message(String body) => Message(
    id: '1',
    address: _sender,
    body: body,
    timestamp: _time,
    isIncoming: true,
  );

  Future<ScamWebsitesController> scamList(WidgetTester tester) async {
    final scams = ScamWebsitesController();
    addTearDown(scams.dispose);
    await tester.runAsync(scams.load);
    return scams;
  }

  /// The conversation of an unknown sender who wrote [body].
  Future<void> openChat(
    WidgetTester tester,
    String body, {
    ReleasedMessages? released,
    ReportController? reports,
  }) async {
    await tester.pumpWidget(
      SafeSmsApp(
        repository: _Repository(message(body)),
        scamWebsites: await scamList(tester),
        released: released,
        reports: reports,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TappableRow).last);
    await tester.pumpAndSettle();
  }

  /// Whether the link can be tapped.
  bool canTap(WidgetTester tester) =>
      tester.widget<MessageBubble>(find.byType(MessageBubble)).links.isNotEmpty;

  /// Taps the link and says yes. The circle of the page never ends by itself.
  Future<void> tapLink(WidgetTester tester) async {
    await tester.tapOnText(find.textRange.ofSubstring('news.example'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.openLinkConfirm));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the link of an unknown sender opens inside the app, after a '
      'question that says so', (tester) async {
    final page = _Page(tester);
    await openChat(tester, 'look $_link');
    await tester.tapOnText(find.textRange.ofSubstring('news.example'));
    await tester.pumpAndSettle();
    expect(find.text('news.example'), findsOneWidget);
    expect(find.text(he.openLinkInside), findsOneWidget);
    await tester.tap(find.text(he.cancel));
    await tester.pumpAndSettle();
    expect(find.byType(MiniBrowserScreen), findsNothing);

    await tapLink(tester);
    expect(find.byType(MiniBrowserScreen), findsOneWidget);
    expect(page.opened, [_link]);
    expect(page.phoneBrowser, isEmpty);

    await tester.tap(find.byTooltip(he.browserClose));
    await tester.pumpAndSettle();
    expect(find.byType(MiniBrowserScreen), findsNothing);
    expect(page.disposed, isTrue);
  });

  group('the link stays closed', () {
    testWidgets('in a scam that was moved back to the inbox', (tester) async {
      final key = ReleasedMessages.keyOf(_sender, _time, _link);
      await openChat(tester, _link, released: _Released(scams: {key}));
      expect(canTap(tester), isFalse);
    });

    testWidgets('when the released messages cannot be read', (tester) async {
      await openChat(tester, _link, released: _Released(fails: true));
      expect(canTap(tester), isFalse);
    });

    testWidgets('from a sender the user blocked', (tester) async {
      final dir = Directory.systemTemp.createTempSync('safesms_browser');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = BlockedSendersStore(File('${dir.path}/blocked.json'))
        ..block(_sender);
      final reports = ReportController(WebsiteReporter(''), store);
      addTearDown(reports.dispose);
      await openChat(tester, _link, reports: reports);
      expect(canTap(tester), isFalse);
    });

    testWidgets('when the message turns out to be a released scam after the '
        'yes', (tester) async {
      final page = _Page(tester);
      final released = _Released();
      await openChat(tester, _link, released: released);
      released.scams = {ReleasedMessages.keyOf(_sender, _time, _link)};
      await tapLink(tester);
      expect(find.byType(MiniBrowserScreen), findsNothing);
      expect(find.text(he.openLinkStopped), findsOneWidget);
      expect(page.opened, isEmpty);
    });
  });

  group('in the spam folder', () {
    Future<void> openHidden(WidgetTester tester, String verdict) async {
      final hidden = _Hidden([
        BlockedSms(
          sender: _sender,
          body: _link,
          timestamp: _time,
          verdict: verdict,
        ),
      ]);
      await tester.pumpWidget(
        SafeSmsApp(
          repository: _Repository(message('hi')),
          scamWebsites: await scamList(tester),
          hiddenMessages: hidden,
          pinStore: _Pins(),
        ),
      );
      await tester.pumpAndSettle();
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (_) => SpamFolderScreen(messages: hidden),
            ),
          );
      await tester.pumpAndSettle();
    }

    testWidgets('a link of an unknown sender opens in the mini browser', (
      tester,
    ) async {
      final page = _Page(tester);
      await openHidden(tester, 'unknown_sender');
      await tester.tap(find.text(he.unknownSenders));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PersonRow));
      await tester.pumpAndSettle();
      await tapLink(tester);
      expect(page.opened, [_link]);
    });

    for (final verdict in ['malicious', 'suspicious', 'timeout', 'error']) {
      testWidgets('a link stays closed after "$verdict"', (tester) async {
        await openHidden(tester, verdict);
        await tester.tap(find.text(he.blockedAsScam));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '1234');
        await tester.tap(find.text(he.pinContinue));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(PersonRow));
        await tester.pumpAndSettle();
        expect(find.textContaining('news.example'), findsOneWidget);
        expect(canTap(tester), isFalse);
      });
    }
  });

  group('the screen', () {
    late _Page page;

    Future<void> show(
      WidgetTester tester, {
      String link = _link,
      Locale locale = const Locale('he'),
      CheckWebsite? check,
    }) async {
      page = _Page(tester);
      final scams = ScamWebsitesController(assets: _ScamList());
      addTearDown(scams.dispose);
      await tester.runAsync(scams.load);
      final whitelist = WhitelistController(_Trusted());
      addTearDown(whitelist.dispose);
      await tester.runAsync(whitelist.load);
      await tester.pumpWidget(
        WhitelistScope(
          controller: whitelist,
          child: ScamWebsitesScope(
            controller: scams,
            child: LinkScope(
              contacts: FakeContactsRepository(),
              released: null,
              checkWebsite: check,
              child: MaterialApp(
                theme: buildSafeSmsTheme(),
                locale: locale,
                supportedLocales: const [Locale('he'), Locale('ar')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                home: const Scaffold(body: Text('before')),
              ),
            ),
          ),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (_) => MiniBrowserScreen(uri: Uri.parse(link)),
            ),
          );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('allows typing only on a trusted website', (tester) async {
      await show(tester);
      expect(await page.say('visit', 'news.example'), isFalse);
      expect(await page.say('visit', 'trusted.example'), isTrue);
      expect(await page.say('visit', 'trusted.example.evil.example'), isFalse);
      expect(find.text(he.browserLookOnly), findsOneWidget);

      await page.say('started', 'trusted.example');
      expect(find.text('trusted.example'), findsOneWidget);
      expect(find.text(he.browserLookOnly), findsNothing);
      await page.say('started', 'news.example');
      expect(find.text(he.browserLookOnly), findsOneWidget);
    });

    group('checks every website before it loads (#235):', () {
      late List<String> asked;
      Verdict? answer;
      Future<Verdict?> check(String host) async {
        asked.add(host);
        return answer;
      }

      setUp(() {
        asked = [];
        answer = null;
      });

      void expectStopped(WidgetTester tester, String host) {
        expect(find.text(he.browserScam), findsOneWidget);
        expect(find.text(host), findsOneWidget);
        // The page is gone, and with it everything it could still do.
        expect(find.byType(AndroidView), findsNothing);
        expect(page.disposed, isTrue);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      }

      testWidgets("a website on the phone's scam list is stopped without "
          'asking the server', (tester) async {
        await show(tester, check: check);
        await page.say('visit', 'news.example');
        await page.say('started', 'news.example');
        expect(await page.say('visit', 'pay.scam.example'), isNull);
        await tester.pump();
        expectStopped(tester, 'pay.scam.example');
        expect(asked, ['news.example']);
      });

      testWidgets('a website the server calls malicious is stopped, also a '
          'trusted one', (tester) async {
        answer = Verdict.malicious;
        await show(tester, check: check);
        expect(await page.say('visit', 'trusted.example'), isNull);
        await tester.pump();
        expectStopped(tester, 'trusted.example');
        expect(asked, ['trusted.example']);
        // Late reports of the page change nothing, and back leaves.
        await page.say('failed');
        await page.say('started', 'news.example');
        expectStopped(tester, 'trusted.example');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(MiniBrowserScreen), findsNothing);
      });

      testWidgets('waits for the answer', (tester) async {
        final later = Completer<Verdict?>();
        await show(tester, check: (_) => later.future);
        var answered = false;
        final reply = page.say('visit', 'news.example')
          ..then((_) => answered = true).ignore();
        await Future<void>.value();
        expect(answered, isFalse);
        later.complete(null);
        expect(await reply, isFalse);
      });

      for (final verdict in [null, Verdict.safe]) {
        testWidgets('with the answer $verdict it loads, and only the trusted '
            'list allows typing', (tester) async {
          answer = verdict;
          await show(tester, check: check);
          expect(await page.say('visit', 'news.example'), isFalse);
          expect(await page.say('visit', 'trusted.example'), isTrue);
          expect(find.text(he.browserScam), findsNothing);
        });
      }

      testWidgets('a check that fails counts as unknown', (tester) async {
        await show(tester, check: (_) => throw StateError('broken'));
        expect(await page.say('visit', 'news.example'), isFalse);
      });
    });

    testWidgets('shows the website that is open, not one that only loads', (
      tester,
    ) async {
      await show(tester);
      await page.say('started', 'news.example');
      await page.say('visit', 'trusted.example');
      await page.say('loading');
      expect(find.text('news.example'), findsOneWidget);
      await page.say('started', 'trusted.example');
      expect(find.text('news.example'), findsNothing);
    });

    testWidgets('says when the page does not open', (tester) async {
      await show(tester);
      await page.say('failed');
      expect(find.text(he.openLinkFailed), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      // Going back shows the page before again.
      await page.say('started', 'news.example');
      expect(find.text(he.openLinkFailed), findsNothing);
    });

    testWidgets('says that a download and another app were blocked', (
      tester,
    ) async {
      await show(tester);
      await page.say('refused', 'download');
      await tester.pumpAndSettle();
      expect(find.text(he.browserNoDownloads), findsOneWidget);
      await page.say('refused', 'app');
      await tester.pumpAndSettle();
      expect(find.text(he.browserNoApps), findsOneWidget);
    });

    testWidgets("the phone's back button goes a page back, then out", (
      tester,
    ) async {
      await show(tester);
      page.canGoBack = true;
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MiniBrowserScreen), findsOneWidget);
      page.canGoBack = false;
      await tester.binding.handlePopRoute();
      await page.say('finished');
      await tester.pumpAndSettle();
      expect(find.byType(MiniBrowserScreen), findsNothing);
    });

    testWidgets('a screen reader hears the name, also when it changes', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await show(tester);
      await page.say('finished');
      final name = find.semantics.byLabel('news.example').evaluate().single;
      expect(name, isSemantics(isHeader: true, isLiveRegion: true));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    for (final size in const [Size(320, 568), Size(360, 640), Size(640, 360)]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final strings in [Strings.he, Strings.ar]) {
          final locale = Locale(strings == Strings.he ? 'he' : 'ar');
          testWidgets('fits $size, text $scale, $locale, with a long name', (
            tester,
          ) async {
            tester.view
              ..devicePixelRatio = 1
              ..physicalSize = size;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.reset);
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final name = '${'bank.co.il.' * 15}evil.example';
            await show(tester, link: 'https://$name/a', locale: locale);
            expect(tester.takeException(), isNull);
            // The end of the name is in view, and so is half of the page.
            final text = tester.getRect(find.text(name));
            final header = tester.getRect(
              find
                  .ancestor(
                    of: find.text(name),
                    matching: find.byType(SingleChildScrollView),
                  )
                  .first,
            );
            expect(text.bottom, lessThanOrEqualTo(header.bottom + 1));
            expect(
              tester.getSize(find.byType(AndroidView)).height,
              greaterThan(size.height / 2),
            );
            await page.say('failed');
            expect(tester.takeException(), isNull);
            expect(find.text(strings.openLinkFailed), findsOneWidget);
            await page.say('visit', 'scam.example');
            await tester.pump();
            expect(tester.takeException(), isNull);
            expect(find.text(strings.browserScam), findsOneWidget);
          });
        }
      }
    }
  });
}
