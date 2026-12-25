// Golden screenshot tests of the screens in the Floating design: inbox,
// conversation, new message and setup (issue #136), and mode choice, settings,
// spam folder and PIN (issue #137). A test
// fails when a screen's colours change, or when something large moves or
// changes size. It does NOT notice one missing icon or a changed word: that
// is less than the difference allowed between computers. So each test also
// looks for the icons and texts that matter by name.
//
// After a deliberate change to the look, update the pictures with:
//   flutter test --update-goldens test/ui/golden_test.dart
// and check the new pictures in test/ui/goldens/ before committing them.
// This can rewrite all the pictures, so commit only the pictures of the
// screens you changed.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/protection_mode.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/setup/default_sms_role.dart';
import 'package:safesms/setup/pin_store.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';
import 'package:safesms/ui/widgets.dart';

/// How far a colour channel may be off (out of 255) and still count as the
/// same colour.
const _channelTolerance = 8;

/// Share of pixels that may change. A pixel counts as changed only inside a
/// flat area of the saved picture, where its neighbours share its colour.
/// On edges, CI's Linux and a Mac draw anti-aliasing a shade apart, so edge
/// pixels are ignored; a recoloured, moved or resized component still
/// changes the flat pixels inside it.
const _changedTolerance = 0.001;

/// Compares with the saved picture, ignoring the anti-aliasing differences
/// between operating systems.
class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final goldenBytes = Uint8List.fromList(await getGoldenBytes(golden));
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      goldenBytes,
    );
    if (result.passed) {
      result.dispose();
      return true;
    }
    final changed = await _changedShare(imageBytes, goldenBytes);
    if (changed != null && changed <= _changedTolerance) {
      result.dispose();
      return true;
    }
    final share = changed == null
        ? 'The picture size changed.'
        : '${(changed * 100).toStringAsFixed(3)}% of the flat pixels changed '
              '(${(_changedTolerance * 100).toStringAsFixed(1)}% allowed).';
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError('$error\n$share');
  }

  /// The share of pixels that changed inside flat areas of [saved], or null
  /// when the sizes differ.
  static Future<double?> _changedShare(Uint8List test, Uint8List saved) async {
    final now = await _pixels(test);
    final before = await _pixels(saved);
    if (now.width != before.width || now.height != before.height) {
      return null;
    }
    final w = before.width;
    final h = before.height;
    final a = now.bytes;
    final b = before.bytes;
    bool same(Uint8List x, int i, Uint8List y, int j) {
      for (var c = 0; c < 4; c++) {
        if ((x[i + c] - y[j + c]).abs() > _channelTolerance) return false;
      }
      return true;
    }

    bool flat(int x, int y) {
      final i = (y * w + x) * 4;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx;
          final ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          if (!same(b, i, b, (ny * w + nx) * 4)) return false;
        }
      }
      return true;
    }

    var changed = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        if (!same(a, i, b, i) && flat(x, y)) changed++;
      }
    }
    return changed / (w * h);
  }

  static Future<({int width, int height, Uint8List bytes})> _pixels(
    Uint8List png,
  ) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pixels = (
      width: image.width,
      height: image.height,
      bytes: data!.buffer.asUint8List(),
    );
    image.dispose();
    codec.dispose();
    return pixels;
  }
}

/// The sample conversations, moved to fixed days in March 2025 so the time
/// labels are the same on every run.
class _FixedTimeRepository implements MessageRepository {
  _FixedTimeRepository(this._messages);

  /// Copies [FakeMessageRepository]'s samples, keeping how long ago each
  /// message was, counted back from 18:00 on 10 March 2025.
  static Future<_FixedTimeRepository> load() async {
    final fake = FakeMessageRepository();
    final created = DateTime.now();
    final end = DateTime(2025, 3, 10, 18);
    final all = <Message>[];
    for (final latest in await fake.conversations()) {
      for (final m in await fake.messages(latest.address, limit: 1000)) {
        final minutesAgo = (created.difference(m.timestamp).inSeconds / 60)
            .round();
        all.add(
          Message(
            id: m.id,
            address: m.address,
            body: m.body,
            timestamp: end.subtract(Duration(minutes: minutesAgo)),
            isIncoming: m.isIncoming,
            contactName: m.contactName,
            failed: m.failed,
          ),
        );
      }
    }
    return _FixedTimeRepository(all);
  }

  final List<Message> _messages;

  @override
  Future<Uint8List?> picture(String id) async => null;

  @override
  Future<List<Message>> conversations() async {
    final latest = <String, Message>{};
    for (final m in _messages) {
      final current = latest[m.address];
      if (current == null || m.timestamp.isAfter(current.timestamp)) {
        latest[m.address] = m;
      }
    }
    return latest.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) async {
    final list =
        _messages
            .where((m) => m.address == address)
            .where((m) => before == null || m.timestamp.isBefore(before))
            .toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return list.length <= limit ? list : list.sublist(list.length - limit);
  }

  @override
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  }) async => [];

  @override
  Future<void> send(String address, String body) async {}

  @override
  Future<void> resend(Message message) async {}

  @override
  Future<void> saveIncoming(Message message) async {}

  @override
  Future<String?> contactName(String address) async => _messages
      .where((m) => m.address == address)
      .map((m) => m.contactName)
      .firstWhere((name) => name != null, orElse: () => null);

  @override
  Stream<Message> get newMessages => const Stream.empty();
}

/// Shows the app on a phone-sized screen (411 x 914, like a Pixel).
Future<void> _pumpApp(
  WidgetTester tester, {
  DefaultSmsRole? role,
  ProtectionModeStore? modeStore,
  PinStore? pinStore,
  HiddenMessages? hiddenMessages,
  WhitelistController? whitelist,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1080 / 411;
  addTearDown(tester.view.reset);
  final repo = await _FixedTimeRepository.load();
  await tester.pumpWidget(
    SafeSmsApp(
      repository: repo,
      role: role,
      modeStore: modeStore,
      pinStore: pinStore,
      hiddenMessages: hiddenMessages,
      whitelist: whitelist,
    ),
  );
  await tester.pumpAndSettle();
}

/// Keeps the protection mode in memory, like the stores below:
/// widget tests cannot wait for real files.
class _MemoryModeStore implements ProtectionModeStore {
  _MemoryModeStore([this.mode]);

  ProtectionMode? mode;

  @override
  Future<ProtectionMode?> read() async => mode;

  @override
  Future<void> write(ProtectionMode mode) async => this.mode = mode;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Has no trusted senders yet.
class _EmptyWhitelistStore implements PersonalWhitelistStore {
  @override
  Future<PersonalWhitelist> read() async => const PersonalWhitelist();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Has no PIN yet.
class _NoPinStore implements PinStore {
  @override
  Future<bool> isSet() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HiddenSamples implements HiddenMessages {
  static BlockedSms _sms(int day, String sender, String body, String verdict) =>
      BlockedSms(
        sender: sender,
        body: body,
        timestamp: DateTime(2025, 3, day, 9),
        verdict: verdict,
      );

  @override
  Future<List<BlockedSms>> all() async => [
    _sms(10, '0500000001', 'שלום, הנה הערך שביקשת', 'unknown_sender'),
    _sms(9, '0500000002', 'אפשר לדבר מחר?', 'unknown_sender'),
    _sms(8, '0500000003', 'https://link-not-published.invalid', 'malicious'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _expectGolden(String name) => expectLater(
  find.byType(SafeSmsApp),
  matchesGoldenFile('goldens/$name.png'),
);

/// The "Known contact" label with its shield, on [count] places.
void _expectKnownContact(Matcher count) {
  expect(find.text(Strings.he.knownContact), count);
  expect(
    find.descendant(
      of: find.byType(TrustLabel),
      matching: find.byIcon(Icons.verified_user),
    ),
    count,
  );
}

void main() {
  setUpAll(() {
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = _TolerantComparator(
      Uri.parse('${local.basedir}golden_test.dart'),
    );
  });

  testWidgets('inbox', (tester) async {
    await _pumpApp(tester);
    expect(find.text(Strings.he.inboxTitle), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.text(Strings.he.newMessage), findsOneWidget);
    _expectKnownContact(findsWidgets);
    await _expectGolden('inbox');
  });

  testWidgets('conversation', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('מיכל'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.text('מיכל'), findsOneWidget);
    // In the header and above every message she sent.
    _expectKnownContact(findsNWidgets(4));
    await _expectGolden('conversation');
  });

  testWidgets('new message', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.newMessage), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    await _expectGolden('compose');

    // A typed number is offered with a dial pad for a picture.
    await tester.enterText(find.byType(TextField), '0501234567');
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.writeTo), findsOneWidget);
    expect(find.byIcon(Icons.dialpad), findsOneWidget);
  });

  testWidgets('setup', (tester) async {
    await _pumpApp(tester, role: FakeDefaultSmsRole(grantOnRequest: false));
    expect(find.byIcon(Icons.shield), findsOneWidget);
    expect(find.text(Strings.he.setupButton), findsOneWidget);
    await _expectGolden('setup');
  });

  testWidgets('setup, after the SMS role was refused', (tester) async {
    await _pumpApp(tester, role: FakeDefaultSmsRole(grantOnRequest: false));
    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.setupRefused), findsOneWidget);
    expect(find.byIcon(Icons.error), findsOneWidget);
    expect(find.text(Strings.he.setupOpenSettings), findsOneWidget);
    await _expectGolden('setup_refused');
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('mode choice, during setup', (tester) async {
    await _pumpApp(
      tester,
      role: FakeDefaultSmsRole(held: true),
      modeStore: _MemoryModeStore(),
    );
    expect(find.text(Strings.he.modeQuestion), findsOneWidget);
    expect(find.widgetWithText(FilledButton, Strings.he.modeStrict), findsOne);
    expect(find.widgetWithText(FilledButton, Strings.he.modeFilter), findsOne);
    expect(find.byIcon(Icons.check_circle), findsNothing);
    await _expectGolden('mode_choice');
  });

  testWidgets('settings, and changing the mode', (tester) async {
    // The inbox shows the settings button only with the trusted lists.
    final whitelist = WhitelistController(_EmptyWhitelistStore());
    addTearDown(whitelist.dispose);
    await _pumpApp(
      tester,
      modeStore: _MemoryModeStore(ProtectionMode.strict),
      whitelist: whitelist,
    );
    await tap(tester, find.byIcon(Icons.settings));
    expect(find.text(Strings.he.settings), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    for (final (icon, title) in [
      (Icons.shield, Strings.he.modeSetting),
      (Icons.verified_user, Strings.he.trustedList),
      (Icons.info, Strings.he.about),
    ]) {
      final row = find.widgetWithText(NavigationRow, title);
      expect(
        find.descendant(of: row, matching: find.byIcon(icon)),
        findsOneWidget,
      );
    }
    await _expectGolden('settings');

    await tap(tester, find.text(Strings.he.modeSetting));
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(FilledButton, Strings.he.modeStrict),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    await _expectGolden('mode_change');
  });

  testWidgets('spam folder', (tester) async {
    await _pumpApp(
      tester,
      pinStore: _NoPinStore(),
      hiddenMessages: _HiddenSamples(),
    );
    await tap(tester, find.text(Strings.he.spamFolder));
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.person_off), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsOneWidget);
    expect(find.text(Strings.he.hiddenCount(2)), findsOneWidget);
    expect(find.text(Strings.he.hiddenCount(1)), findsOneWidget);
    await _expectGolden('spam_folder');

    await tap(tester, find.text(Strings.he.unknownSenders));
    expect(find.byType(PersonRow), findsNWidgets(2));
    await _expectGolden('spam_unknown_senders');

    await tap(tester, find.text('0500000001'));
    expect(find.byType(MessageBubble), findsOneWidget);
    expect(find.text(Strings.he.releaseMessage), findsOneWidget);
    expect(find.byIcon(Icons.move_to_inbox), findsOneWidget);
    await _expectGolden('spam_message');
  });

  testWidgets('choosing a PIN', (tester) async {
    await _pumpApp(
      tester,
      pinStore: _NoPinStore(),
      hiddenMessages: _HiddenSamples(),
    );
    await tap(tester, find.text(Strings.he.spamFolder));
    await tap(tester, find.text(Strings.he.blockedAsScam));
    expect(find.text(Strings.he.pinChoose), findsOneWidget);
    expect(find.text(Strings.he.pinContinue), findsOneWidget);
    await _expectGolden('pin_choose');
  });
}
