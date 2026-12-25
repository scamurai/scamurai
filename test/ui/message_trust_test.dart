import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/checked_messages.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/message_trust.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/whitelist_scope.dart';
import 'package:safesms/ui/widgets.dart';

/// In memory: widget tests cannot wait for real files.
class _Checked implements CheckedMessages {
  final keys = <String>{};

  @override
  File get file => throw UnimplementedError();

  @override
  Future<void> add({
    required String sender,
    required String body,
    required DateTime timestamp,
  }) async => keys.add(
    CheckedMessages.keyOf(sender: sender, body: body, timestamp: timestamp),
  );

  @override
  Future<Set<String>> read() async => {...keys};
}

class _Trusted implements PersonalWhitelistStore {
  List<String> senders = ['MyShop'];

  @override
  Future<PersonalWhitelist> read() async => PersonalWhitelist(senders: senders);

  @override
  Future<bool> addSender(String sender) async {
    senders = [...senders, sender];
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Only the messages the test puts in.
class _Repository extends FakeMessageRepository {
  final all = <Message>[];
  final _stored = StreamController<Message>.broadcast();

  @override
  Stream<Message> get newMessages => _stored.stream;

  @override
  Future<void> saveIncoming(Message message) async {
    all.add(message);
    _stored.add(message);
  }

  @override
  Future<List<Message>> conversations() async {
    final latest = {for (final m in all) m.address: m};
    return latest.values.toList();
  }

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
      if ((address ?? m.address) == m.address && m.body.contains(text)) m,
  ];

  @override
  Future<String?> contactName(String address) async => null;
}

void main() {
  const he = Strings.he;
  late _Repository repository;
  late _Checked checked;
  var minute = 0;

  Message message(
    String sender,
    String body, {
    String? name,
    bool mine = false,
  }) => Message(
    id: '${minute++}',
    address: sender,
    body: body,
    timestamp: DateTime(2026, 12, 23, 9, minute),
    isIncoming: !mine,
    contactName: name,
  );

  Future<void> pump(WidgetTester tester) async {
    final whitelist = WhitelistController(_Trusted());
    final controller = CheckedMessagesController(
      checked,
      newMessages: repository.newMessages,
    );
    addTearDown(whitelist.dispose);
    addTearDown(controller.dispose);
    await tester.runAsync(whitelist.load);
    await tester.runAsync(controller.load);
    await tester.pumpWidget(
      SafeSmsApp(
        repository: repository,
        whitelist: whitelist,
        checkedMessages: controller,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The labels inside [place], in order.
  List<TrustLevel> labels(WidgetTester tester, Finder place) {
    final found = find.descendant(of: place, matching: find.byType(TrustLabel));
    return [for (final w in tester.widgetList<TrustLabel>(found)) w.level];
  }

  Finder row(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(TappableRow));

  Finder received(String text) => find.ancestor(
    of: find.text(text),
    matching: find.byKey(const ValueKey('received')),
  );

  /// The name at the top of the conversation.
  final header = find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.namesRoute == true,
  );

  setUp(() {
    repository = _Repository();
    checked = _Checked();
  });

  final cases = <TrustLevel, (String, String?)>{
    TrustLevel.knownContact: ('0501111111', 'מיכל'),
    TrustLevel.trustedSender: ('MyShop', null),
    TrustLevel.checked: ('0502222222', null),
    TrustLevel.unknownSender: ('0503333333', null),
  };

  for (final MapEntry(key: level, value: (sender, name)) in cases.entries) {
    testWidgets('a message shows only ${level.name} in the inbox and in the '
        'search, and in the conversation once', (tester) async {
      const text = 'details https://news.example/a';
      final sms = message(sender, text, name: name);
      repository.all.add(sms);
      if (level == TrustLevel.checked) {
        await checked.add(sender: sender, body: text, timestamp: sms.timestamp);
      }
      await pump(tester);
      expect(labels(tester, row(text)), [level]);

      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      // What is about the sender is with the name, not at the message.
      final isChecked = level == TrustLevel.checked;
      expect(labels(tester, received(text)), [if (isChecked) level]);
      expect(labels(tester, header), [
        isChecked ? TrustLevel.unknownSender : level,
      ]);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'details');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(labels(tester, find.byType(TappableRow).last), [level]);
    });
  }

  testWidgets('a sender of the bundled list is a trusted sender', (
    tester,
  ) async {
    repository.all.add(message('Leumi', 'hello'));
    await pump(tester);
    expect(labels(tester, row('hello')), [TrustLevel.trustedSender]);
  });

  testWidgets('a conversation says once who the sender is, and only a checked '
      'message has its own label', (tester) async {
    final first = message('0502222222', 'one https://news.example/a');
    repository.all.addAll([
      first,
      message('0502222222', 'two'),
      message('0502222222', 'three', mine: true),
    ]);
    await checked.add(
      sender: first.address,
      body: first.body,
      timestamp: first.timestamp,
    );
    await pump(tester);
    // The newest message is the user's own.
    expect(find.byType(TrustLabel), findsNothing);
    await tester.tap(find.textContaining('three'));
    await tester.pumpAndSettle();
    expect(labels(tester, received(first.body)), [TrustLevel.checked]);
    expect(labels(tester, received('two')), isEmpty);
    expect(labels(tester, header), [TrustLevel.unknownSender]);
    expect(find.byType(TrustLabel), findsNWidgets(2));
  });

  testWidgets('a checked message that arrives now is labelled at once', (
    tester,
  ) async {
    await pump(tester);
    final sms = message('0502222222', 'new https://news.example/a');
    await checked.add(
      sender: sms.address,
      body: sms.body,
      timestamp: sms.timestamp,
    );
    await repository.saveIncoming(sms);
    await tester.pumpAndSettle();
    expect(labels(tester, row(sms.body)), [TrustLevel.checked]);
  });

  testWidgets('trusting the sender changes the label at once', (tester) async {
    repository.all.add(message('0503333333', 'hello'));
    await pump(tester);
    await tester.tap(find.text('hello'));
    await tester.pumpAndSettle();
    expect(labels(tester, header), [TrustLevel.unknownSender]);
    await tester.tap(find.text(he.trustSender));
    await tester.pumpAndSettle();
    await tester.tap(find.text(he.trustConfirm));
    await tester.pumpAndSettle();
    expect(labels(tester, header), [TrustLevel.trustedSender]);
    expect(labels(tester, received('hello')), isEmpty);
  });

  testWidgets('a screen reader hears the sender with their label, and '
      '"Checked" with the message', (tester) async {
    final handle = tester.ensureSemantics();
    final sms = message('0503333333', 'hello https://news.example/a');
    repository.all.add(sms);
    await checked.add(
      sender: sms.address,
      body: sms.body,
      timestamp: sms.timestamp,
    );
    await pump(tester);
    await tester.tap(find.text(sms.body));
    await tester.pumpAndSettle();
    String heard(Finder at) => tester.getSemantics(at).getSemanticsData().label;
    expect(heard(header), contains('0503333333'));
    expect(heard(header), contains(he.unknownSender));
    expect(heard(received(sms.body)), contains(he.checkedMessage));
    expect(heard(received(sms.body)), contains('hello'));
    handle.dispose();
  });

  testWidgets('someone the user only wrote to is not an "unknown sender"', (
    tester,
  ) async {
    repository.all.add(message('0503333333', 'hi', mine: true));
    await pump(tester);
    await tester.tap(find.textContaining('hi'));
    await tester.pumpAndSettle();
    expect(find.byType(TrustLabel), findsNothing);
  });
}
