import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';
import 'package:safesms/lists/list_updates.dart';
import 'package:safesms/lists/signed_lists.dart';
import 'package:safesms/sms/cleanup_record.dart';
import 'package:safesms/ui/scam_link_warning.dart';

class _UnreadableFile extends Fake implements File {
  _UnreadableFile(this.path);

  @override
  final String path;

  @override
  Future<int> length() async => throw const FileSystemException('I/O error');
}

void main() {
  final algorithm = Ed25519();
  late SimpleKeyPair pair;
  late SimplePublicKey publicKey;
  late Directory temp;
  late File cache;
  late HttpServer server;
  late Uri url;
  late SignedLists lists;
  late String response;
  late List<String> requests;

  Future<String> signed(
    int version, {
    List<Object> domains = const ['new.example'],
    List<Object> senders = const [
      {'sender': 'Example', 'owner': 'Example Bank', 'source': 'test'},
    ],
  }) async {
    final payload = utf8.encode(
      jsonEncode({
        'version': version,
        'blockedDomains': domains,
        'trustedSenders': senders,
      }),
    );
    final signature = await algorithm.sign(payload, keyPair: pair);
    return jsonEncode({
      'payload': base64Encode(payload),
      'signature': base64Encode(signature.bytes),
    });
  }

  setUp(() async {
    pair = await algorithm.newKeyPair();
    publicKey = await pair.extractPublicKey();
    temp = await Directory.systemTemp.createTemp('lists_test_');
    cache = File('${temp.path}/signed-lists.json');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    url = Uri.parse('http://127.0.0.1:${server.port}/lists/v1');
    requests = [];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add('${request.method} ${request.uri} $body');
      if (response == 'redirect') {
        await request.response.redirect(url);
      } else {
        request.response.write(response);
        await request.response.close();
      }
    });
    lists = SignedLists(cache, url, publicKey, 1);
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  test(
    'a running reader sees new blocks and trusted senders in one update',
    () async {
      final reader = SignedLists(cache, url, publicKey, 1);
      expect(await reader.current(), isNull);
      response = await signed(2);
      expect(await lists.refresh(), isTrue);
      final snapshot = (await reader.current())!;
      expect(snapshot.version, 2);
      expect(await cache.readAsString(), response);
      final filter = RulesSmsFilter.fromJson('[]', snapshot.domainsJson);
      final message = Sms(
        sender: 'Example',
        body: 'Visit https://new.example/x',
        isContact: false,
        timestamp: DateTime(2026),
      );
      expect(filter.decide(message), Verdict.malicious);
      final assets = SignedListAssets(Future.value(reader));
      final trusted = BundledWhitelist.fromJson(
        await assets.loadString(BundledWhitelist.sendersAsset),
        '[]',
      );
      expect(trusted.senders, {'Example'});
      response = await signed(3, domains: ['next.example']);
      expect(await lists.refresh(), isTrue);
      final changed = (await reader.current())!;
      expect(changed.version, 3);
      expect(
        RulesSmsFilter.fromJson('[]', changed.domainsJson).decide(message),
        Verdict.safe,
      );

      // Roll back the contents by signing the original entries at a new version.
      response = await signed(4);
      expect(await lists.refresh(), isTrue);
      final restored = (await reader.current())!;
      expect(restored.version, 4);
      expect(restored.domainsJson, snapshot.domainsJson);
      expect(
        RulesSmsFilter.fromJson('[]', restored.domainsJson).decide(message),
        Verdict.malicious,
      );
      expect(requests, List.filled(3, 'GET /lists/v1 '));
    },
  );

  test(
    'inbox cleanup follows the active domains, not sender changes',
    () async {
      const bundled = '[\n  "old.example"\n]\n';
      CleanupRecord record(ListSnapshot? snapshot) => CleanupRecord(
        File('${temp.path}/${CleanupRecord.fileName}'),
        changes: File('${temp.path}/${CleanupRecord.changesFileName}'),
        rules: ['[]', snapshot?.blocklistFor(bundled) ?? bundled],
      );
      final initial = record(null);
      await initial.markDone(await initial.state());
      response = await signed(2, domains: ['old.example']);
      expect(await lists.refresh(), isTrue);
      final equivalent = record(await lists.current());
      expect(await equivalent.isDone(await equivalent.state()), isTrue);

      response = await signed(3);
      expect(await lists.refresh(), isTrue);
      final changed = record(await lists.current());
      expect(await changed.isDone(await changed.state()), isFalse);
      await changed.markDone(await changed.state());

      response = await signed(4, senders: []);
      expect(await lists.refresh(), isTrue);
      final sendersOnly = record(await lists.current());
      expect(await sendersOnly.isDone(await sendersOnly.state()), isTrue);
    },
  );

  test(
    'contact warnings follow signed updates and ignore stale lists',
    () async {
      final reader = SignedLists(cache, url, publicKey, 1);
      final warnings = ScamWebsitesController(
        assets: SignedListAssets(Future.value(reader)),
      );
      addTearDown(warnings.dispose);
      const body = 'Visit https://new.example/x';
      response = await signed(2, domains: ['old.example']);
      expect(await lists.refresh(), isTrue);
      await warnings.load();
      expect(warnings.isLinkedIn(body), isFalse);

      response = await signed(3);
      expect(await lists.refresh(), isTrue);
      await warnings.load();
      expect(warnings.isLinkedIn(body), isTrue);

      response = await signed(2, domains: ['old.example']);
      expect(await lists.refresh(), isFalse);
      await warnings.load();
      expect(warnings.isLinkedIn(body), isTrue);
    },
  );

  test('a tampered download cannot replace the verified cache', () async {
    final good = response = await signed(2);
    expect(await lists.refresh(), isTrue);
    final forged = jsonDecode(await signed(3)) as Map<String, dynamic>;
    forged['payload'] = jsonDecode(await signed(4))['payload'];
    response = jsonEncode(forged);
    expect(await lists.refresh(), isFalse);
    expect(await cache.readAsString(), good);
    expect((await lists.current())!.version, 2);
    await cache.writeAsString(response);
    expect((await lists.current())!.version, 2);
    expect(await SignedLists(cache, url, publicKey, 1).current(), isNull);
  });

  test(
    'equal and older signed versions lose to disk and bundled versions',
    () async {
      final good = response = await signed(5);
      expect(await lists.refresh(), isTrue);
      for (final version in [4, 5]) {
        response = await signed(version, domains: ['other.example']);
        final restarted = SignedLists(cache, url, publicKey, 1);
        expect(await restarted.refresh(), isFalse);
        expect((await restarted.current())!.version, 5);
        expect(await cache.readAsString(), good);
      }
      final updatedApp = SignedLists(cache, url, publicKey, 6);
      expect(await updatedApp.current(), isNull);
      response = await signed(6);
      expect(await updatedApp.refresh(), isFalse);
      response = await signed(7);
      expect(await updatedApp.refresh(), isTrue);
    },
  );

  test('a transient read failure cannot downgrade a newer list', () async {
    final good = await signed(5);
    await cache.writeAsString(good);
    final freshJob = SignedLists(
      _UnreadableFile(cache.path),
      url,
      publicKey,
      1,
    );
    response = await signed(2);
    expect(await freshJob.current(), isNull);
    expect(await freshJob.refresh(), isFalse);
    expect(await cache.readAsString(), good);
  });

  test(
    'wrong key, malformed lists and oversized files keep the last good copy',
    () async {
      final good = response = await signed(2);
      expect(await lists.refresh(), isTrue);
      for (final invalid in [
        await signed(3, domains: ['https://not-a-host.example']),
        await signed(
          3,
          senders: [
            {'sender': 'Missing source'},
          ],
        ),
        await signed(3, domains: []),
        'not JSON',
        '{"payload":"","signature":""}',
        'X' * 262145,
      ]) {
        response = invalid;
        expect(await lists.refresh(), isFalse);
      }
      pair = await algorithm.newKeyPair();
      response = await signed(3);
      expect(await lists.refresh(), isFalse);
      expect(await cache.readAsString(), good);
    },
  );

  test('no redirects and no activation when download is unavailable', () async {
    response = 'redirect';
    expect(await lists.refresh(), isFalse);
    expect(requests, ['GET /lists/v1 ']);
    await server.close(force: true);
    expect(await lists.refresh(), isFalse);
    expect(await cache.exists(), isFalse);
  });

  test(
    'only a configured HTTPS list endpoint is accepted in release',
    () async {
      for (final address in [
        url.toString(),
        'http://example.com/lists/v1',
        'https://user@example.com/lists/v1',
        'https://example.com/lists/v1?x=1',
        'https://example.com/lists/v1#data',
        'https://example.com/check',
      ]) {
        expect(
          await SignedLists.configured(
            temp,
            address: address,
            key: base64Encode(publicKey.bytes),
            allowLoopbackHttp: false,
          ),
          isNull,
        );
      }
      expect(
        await SignedLists.configured(
          temp,
          address: 'https://example.com/lists/v1',
          key: 'bad',
        ),
        isNull,
      );
    },
  );
}
