import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_links');
  });
  tearDown(() => dir.delete(recursive: true));

  Future<Verdict> handle(
    String body, {
    Verdict server = Verdict.suspicious,
    Future<Whitelist> Function()? readWhitelist,
  }) {
    final handler = IncomingSmsHandler(
      filter: RulesSmsFilter.fromJson(
        File(RulesSmsFilter.rulesAsset).readAsStringSync(),
        File(RulesSmsFilter.blocklistAsset).readAsStringSync(),
      ),
      checkReputation: (sms, local) async =>
          local == Verdict.safe ? server : local,
      readWhitelist:
          readWhitelist ??
          () async => Whitelist(
            const BundledWhitelist(domains: {'gov.il'}),
            const PersonalWhitelist(
              senders: ['VillageDelivery'],
              websites: ['clinic.example', 'il-post-delivery.example'],
            ),
          ),
      repository: FakeMessageRepository(),
      hiddenStore: HiddenStore(File('${dir.path}/${HiddenStore.fileName}')),
      lookupContact: (_) async => null,
      notify: (_, _, _) async {},
    );
    return handler.handle(
      sender: 'VillageDelivery',
      body: body,
      timestamp: DateTime(2026, 12, 21),
    );
  }

  test('a trusted website is delivered when the server is unsure', () async {
    expect(await handle('https://clinic.example/a'), Verdict.safe);
    expect(await handle('https://www.btl.gov.il/'), Verdict.safe);
  });

  test('ordinary words with a dot do not hide a trusted website', () async {
    for (final text in [
      'נא להביא ת.ז לתור https://clinic.example/a',
      'התור נקבע.לפרטים https://clinic.example/a',
    ]) {
      expect(await handle(text), Verdict.safe, reason: text);
    }
  });

  test('one other link keeps the message hidden', () async {
    expect(
      await handle('https://clinic.example https://other.example'),
      Verdict.suspicious,
    );
  });

  test('a trusted sender alone does not vouch for a link', () async {
    expect(await handle('https://other.example'), Verdict.suspicious);
  });

  test('a website the server knows as a scam stays blocked', () async {
    expect(
      await handle('https://clinic.example/a', server: Verdict.malicious),
      Verdict.malicious,
    );
  });

  test('a blocklisted website stays blocked, also when trusted', () async {
    expect(await handle('https://il-post-delivery.example'), Verdict.malicious);
  });

  test('without a readable whitelist the message stays hidden', () async {
    expect(
      await handle(
        'https://clinic.example/a',
        readWhitelist: () async => throw const FileSystemException('disk'),
      ),
      Verdict.suspicious,
    );
  });
}
