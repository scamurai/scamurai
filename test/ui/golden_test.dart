// Golden screenshot tests of the four existing screens in the Floating
// design (issue #136): inbox, conversation, new message and setup. A test
// fails when a screen's layout, colours or components change.
//
// After a deliberate change to the look, update the pictures with:
//   flutter test --update-goldens test/ui/golden_test.dart
// and check the new pictures in test/ui/goldens/ before committing them.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/setup/default_sms_role.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';

/// Share of pixels that may differ from the saved picture. CI runs on Linux
/// and the pictures may be made on a Mac, which anti-alias edges a little
/// differently; a moved, resized or recoloured component changes far more.
const _tolerance = 0.01;

/// Compares with the saved picture, allowing [_tolerance] of the pixels to
/// differ.
class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= _tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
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
Future<void> _pumpApp(WidgetTester tester, {DefaultSmsRole? role}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1080 / 411;
  addTearDown(tester.view.reset);
  final repo = await _FixedTimeRepository.load();
  await tester.pumpWidget(SafeSmsApp(repository: repo, role: role));
  await tester.pumpAndSettle();
}

Future<void> _expectGolden(String name) => expectLater(
  find.byType(SafeSmsApp),
  matchesGoldenFile('goldens/$name.png'),
);

void main() {
  setUpAll(() {
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = _TolerantComparator(
      Uri.parse('${local.basedir}golden_test.dart'),
    );
  });

  testWidgets('inbox', (tester) async {
    await _pumpApp(tester);
    await _expectGolden('inbox');
  });

  testWidgets('conversation', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('מיכל'));
    await tester.pumpAndSettle();
    await _expectGolden('conversation');
  });

  testWidgets('new message', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text(Strings.he.newMessage));
    await tester.pumpAndSettle();
    await _expectGolden('compose');
  });

  testWidgets('setup', (tester) async {
    await _pumpApp(tester, role: FakeDefaultSmsRole(grantOnRequest: false));
    await _expectGolden('setup');
  });

  testWidgets('setup, after the SMS role was refused', (tester) async {
    await _pumpApp(tester, role: FakeDefaultSmsRole(grantOnRequest: false));
    await tester.tap(find.text(Strings.he.setupButton));
    await tester.pumpAndSettle();
    await _expectGolden('setup_refused');
  });
}
