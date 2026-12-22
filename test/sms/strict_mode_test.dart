import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/fake_sms_filter.dart';
import 'package:safesms/filter/protection_mode.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';

void main() {
  const contact = '+972500000001';
  const stranger = '+972529999999';

  late Directory dir;
  late HiddenStore hidden;
  late FakeMessageRepository repo;
  late List<String> notified;
  late ProtectionMode? mode;
  late bool contactsAllowed;
  late bool lookupFails;
  late bool whitelistFails;
  late IncomingSmsHandler handler;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_strict');
    hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    repo = FakeMessageRepository();
    notified = [];
    mode = ProtectionMode.strict;
    contactsAllowed = true;
    lookupFails = false;
    whitelistFails = false;
    handler = IncomingSmsHandler(
      filter: const FakeSmsFilter(),
      repository: repo,
      hiddenStore: hidden,
      lookupContact: (address) async {
        if (lookupFails) throw PlatformException(code: 'IllegalState');
        return contactsAllowed && address == contact ? 'מיכל' : null;
      },
      notify: (address, _, _) async => notified.add(address),
      readMode: () async => mode,
      canReadContacts: () async => contactsAllowed,
      readWhitelist: () async {
        if (whitelistFails) throw const FileSystemException('disk');
        return Whitelist(
          const BundledWhitelist(senders: {'BituahLeumi'}),
          const PersonalWhitelist(senders: ['050-123-4567']),
        );
      },
    );
  });
  tearDown(() => dir.delete(recursive: true));

  Future<Verdict> receive(
    String sender, {
    String body = 'שלום',
    Future<bool> Function()? claim,
  }) => handler.handle(
    sender: sender,
    body: body,
    timestamp: DateTime(2026, 12, 21, 20),
    claim: claim,
  );

  Future<List<String>> hiddenVerdicts() async => [
    for (final sms in await hidden.all()) sms.verdict,
  ];

  test('an unknown sender is hidden, with no notification', () async {
    expect(await receive(stranger), Verdict.suspicious);
    expect(await hiddenVerdicts(), [unknownSenderVerdict]);
    expect(notified, isEmpty);
    expect(await repo.messages(stranger), isEmpty);
  });

  test('contacts and both whitelists are delivered', () async {
    for (final sender in [contact, 'BituahLeumi', '+972501234567']) {
      expect(await receive(sender), Verdict.safe, reason: sender);
    }
    expect(notified, [contact, 'BituahLeumi', '+972501234567']);
    expect(await hiddenVerdicts(), isEmpty);
  });

  test('a scam keeps its own verdict, also from a trusted sender', () async {
    await receive(stranger, body: 'SCAM');
    await receive('BituahLeumi', body: 'SCAM');
    final verdicts = await hiddenVerdicts();
    expect(verdicts, hasLength(2));
    expect(verdicts, isNot(contains(unknownSenderVerdict)));
    expect(notified, isEmpty);
  });

  test('without a choice, or in filter mode, nobody is hidden', () async {
    for (final other in [null, ProtectionMode.filter]) {
      mode = other;
      expect(await receive(stranger), Verdict.safe);
    }
    expect(await hiddenVerdicts(), isEmpty);
  });

  test('a new choice counts from the next message', () async {
    mode = ProtectionMode.filter;
    expect(await receive(stranger), Verdict.safe);
    mode = ProtectionMode.strict;
    expect(await receive(stranger), Verdict.suspicious);
  });

  test('without access to contacts nobody is hidden as unknown', () async {
    contactsAllowed = false;
    expect(await receive(contact), Verdict.safe);
    expect(await hiddenVerdicts(), isEmpty);
  });

  test('a failed contact lookup hides nobody as unknown', () async {
    lookupFails = true;
    expect(await receive(contact), Verdict.safe);
    expect(notified, [contact]);
    expect(await receive(stranger, body: 'SCAM'), isNot(Verdict.safe));
    expect(await hiddenVerdicts(), isNot(contains(unknownSenderVerdict)));

    // The next message is checked as usual again.
    lookupFails = false;
    expect(await receive(stranger), Verdict.suspicious);
  });

  test('an unreadable whitelist hides strangers, not contacts', () async {
    whitelistFails = true;
    expect(await receive(stranger), Verdict.suspicious);
    expect(await receive(contact), Verdict.safe);
  });

  test('an unknown sender decided too late stays hidden', () async {
    // The native side already hid it as "timeout".
    expect(
      await receive(stranger, claim: () async => false),
      Verdict.suspicious,
    );
    expect(notified, isEmpty);
    expect(await repo.messages(stranger), isEmpty);
  });
}
