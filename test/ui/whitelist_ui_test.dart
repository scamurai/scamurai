import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';

/// Keeps the list in memory: widget tests cannot wait for real files.
class _MemoryStore implements PersonalWhitelistStore {
  PersonalWhitelist list = const PersonalWhitelist();
  bool fails = false;

  @override
  File get file => throw UnimplementedError();

  @override
  Future<PersonalWhitelist> read() async => list;

  @override
  Future<bool> addSender(String sender) async {
    if (fails) throw const FileSystemException('disk');
    if (sender.trim().isEmpty) return false;
    list = PersonalWhitelist(
      senders: [...list.senders, sender],
      websites: list.websites,
    );
    return true;
  }

  @override
  Future<bool> addWebsite(String input) async {
    final website = websiteToTrust(input);
    if (website == null) return false;
    list = PersonalWhitelist(
      senders: list.senders,
      websites: [...list.websites, website],
    );
    return true;
  }

  @override
  Future<void> removeSender(String sender) async {
    list = PersonalWhitelist(
      senders: [...list.senders.where((s) => s != sender)],
      websites: list.websites,
    );
  }

  @override
  Future<void> removeWebsite(String website) async {
    list = PersonalWhitelist(
      senders: list.senders,
      websites: [...list.websites.where((w) => w != website)],
    );
  }
}

void main() {
  const he = Strings.he;
  late _MemoryStore store;

  Future<void> pumpApp(WidgetTester tester) async {
    store = _MemoryStore();
    final controller = WhitelistController(store);
    addTearDown(controller.dispose);
    await tester.runAsync(controller.load);
    expect(controller.whitelist, isNotNull);
    await tester.pumpWidget(
      SafeSmsApp(repository: FakeMessageRepository(), whitelist: controller),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openList(WidgetTester tester) async {
    await tester.tap(find.byTooltip(he.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.trustedList));
    await tester.pumpAndSettle();
  }

  testWidgets('trusting an unknown sender asks first', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('+972500000099'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(he.trustSender));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.cancel));
    await tester.pumpAndSettle();
    expect(store.list.senders, isEmpty);

    await tester.tap(find.text(he.trustSender));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.trustConfirm));
    await tester.pumpAndSettle();
    expect(store.list.senders, ['+972500000099']);
    expect(find.text(he.trustSender), findsNothing);
    expect(find.text(he.trustedByYou), findsOneWidget);
  });

  testWidgets('a failed save is said and trusts nobody', (tester) async {
    await pumpApp(tester);
    store.fails = true;
    await tester.tap(find.text('+972500000099'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.trustSender));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.trustConfirm));
    await tester.pumpAndSettle();
    expect(find.text(he.trustSaveFailed), findsOneWidget);
    expect(find.text(he.trustSender), findsOneWidget);
  });

  testWidgets('a contact has no trust button', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('מיכל'));
    await tester.pumpAndSettle();
    expect(find.text(he.trustSender), findsNothing);
    expect(find.text(he.trustedByYou), findsNothing);
  });

  testWidgets('senders and websites are added and removed in settings', (
    tester,
  ) async {
    await pumpApp(tester);
    await openList(tester);

    await tester.enterText(find.byType(TextField).first, 'VillageDelivery');
    await tester.tap(find.text(he.addTrusted).first);
    await tester.pumpAndSettle();
    expect(store.list.senders, ['VillageDelivery']);
    expect(find.text('VillageDelivery'), findsOneWidget);

    await tester.ensureVisible(find.text(he.addTrusted).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'bit.ly/x');
    await tester.tap(find.text(he.addTrusted).last);
    await tester.pumpAndSettle();
    expect(find.text(he.websiteRefused), findsOneWidget);
    expect(store.list.websites, isEmpty);

    await tester.enterText(find.byType(TextField).last, 'clinic.example');
    await tester.ensureVisible(find.text(he.addTrusted).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.addTrusted).last);
    await tester.pumpAndSettle();
    expect(find.text(he.websiteRefused), findsNothing);
    expect(store.list.websites, ['clinic.example']);

    final remove = find.byTooltip(he.removeTrusted('VillageDelivery'));
    await tester.ensureVisible(remove);
    await tester.pumpAndSettle();
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.cancel));
    await tester.pumpAndSettle();
    expect(store.list.senders, ['VillageDelivery']);

    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(
      find.text(he.removeQuestion('VillageDelivery')),
      findsOneWidget,
    );
    await tester.tap(find.text(he.removeConfirm));
    await tester.pumpAndSettle();
    expect(store.list.senders, isEmpty);
  });

  testWidgets('without a whitelist there is no settings button', (
    tester,
  ) async {
    await tester.pumpWidget(SafeSmsApp(repository: FakeMessageRepository()));
    await tester.pumpAndSettle();
    expect(find.byTooltip(he.settings), findsNothing);
  });
}
