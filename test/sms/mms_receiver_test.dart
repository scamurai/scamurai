import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/fake_sms_filter.dart';
import 'package:safesms/filter/protection_mode.dart';
import 'package:safesms/filter/reputation_filter.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/fake_message_repository.dart';
import 'package:safesms/sms/hidden_store.dart';
import 'package:safesms/sms/incoming_sms_handler.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/sms/mms_receiver.dart';
import 'package:safesms/sms/release_hidden_sms.dart';

import 'mms_test_data.dart';

const _sender = '+972500000001';

void main() {
  late Directory dir;
  late Directory folder;
  late _Phone phone;
  late HiddenStore hidden;
  late List<String> notified;
  late DateTime now;
  ProtectionMode? mode;
  String? contact;

  MmsReceiver receiver({
    SmsFilter filter = const FakeSmsFilter(),
    ReputationFilter? reputation,
  }) => MmsReceiver(
    folder: folder,
    handler: () => IncomingSmsHandler(
      filter: filter,
      checkReputation: reputation?.check,
      repository: phone,
      hiddenStore: hidden,
      lookupContact: (_) async => contact,
      readMode: () async => mode,
      notify: (address, title, body) async => notified.add('$title|$body'),
    ),
    hiddenStore: hidden,
    phone: phone,
    now: () => now,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_mms');
    folder = await Directory(
      '${dir.path}/${MmsReceiver.folderName}',
    ).create(recursive: true);
    phone = _Phone(folder);
    hidden = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    notified = [];
    now = DateTime.now();
    mode = null;
    contact = null;
  });

  tearDown(() => dir.delete(recursive: true));

  /// What `MmsDeliverReceiver.kt` does; returns the name of the files.
  Future<String> arrive({
    Uint8List? notification,
    DateTime? at,
    int subscription = 1,
  }) async {
    final name = '${(at ?? now).millisecondsSinceEpoch}_$subscription';
    await File(
      '${folder.path}/$name.ind',
    ).writeAsBytes(notification ?? mmsNotification());
    return name;
  }

  Future<void> release(BlockedSms sms) => releaseHiddenSms(
    sms,
    hiddenStore: hidden,
    save: phone.saveIncoming,
    released: ReleasedMessages(File('${dir.path}/released')),
    readMessages: phone.messages,
    isMmsSaved: phone.isSaved,
  );

  List<String> files() =>
      [for (final file in folder.listSync()) file.uri.pathSegments.last]
        ..sort();

  test('downloads, stores with the picture, notifies and answers', () async {
    phone.server['http://mmsc.example/m1'] = mmsMessage([
      textPart('שבת שלום'),
      filePart('image/png', onePixel),
    ]);
    final name = await arrive(subscription: 3);
    final mms = receiver();

    expect(await mms.process(), 1);
    expect(phone.downloads, ['$name http://mmsc.example/m1 3']);
    expect(phone.saved, isEmpty);

    phone.finishDownloads();
    expect(await mms.process(), 0);
    final stored = phone.saved.single;
    expect(stored.address, _sender);
    expect(stored.body, 'שבת שלום');
    expect(stored.mms!.content.parts.last.data, onePixel);
    expect(stored.timestamp.millisecond, 0);
    expect(notified, ['$_sender|שבת שלום']);
    expect(phone.answers, ['$name http://mmsc.example/m1 3']);
    expect(await hidden.all(), isEmpty);
    expect(files(), isEmpty);
  });

  for (final (sent, address) in [
    ('972500000001/TYPE=PLMN', _sender),
    ('0500000001/TYPE=PLMN', '0500000001'),
    ('97250/TYPE=PLMN', '97250'),
    ('13125550123/TYPE=PLMN', '13125550123'),
  ]) {
    test('the sender $sent is $address', () async {
      phone.server['http://mmsc.example/m1'] = mmsMessage([
        textPart('שבת שלום'),
      ], sender: sent);
      await arrive();
      final mms = receiver();
      await mms.process();
      phone.finishDownloads();
      await mms.process();
      expect(phone.saved.single.address, address);
      expect(notified, ['$address|שבת שלום']);
    });
  }

  test('a blocklisted link hides the message, and its picture is '
      'kept until it is released', () async {
    final filter = RulesSmsFilter.fromJson(
      await File('lib/filter/data/rules.json').readAsString(),
      await File('lib/filter/data/blocked_domains.json').readAsString(),
    );
    phone.server['http://mmsc.example/m1'] = mmsMessage([
      textPart('Check https://il-post-delivery.example/'),
      filePart('image/png', onePixel),
    ]);
    await arrive();
    final mms = receiver(filter: filter);
    await mms.process();
    phone.finishDownloads();
    await mms.process();

    expect(phone.saved, isEmpty);
    expect(notified, isEmpty);
    final blocked = (await hidden.all()).single;
    expect(blocked.verdict, isNot('safe'));
    expect(blocked.hasFiles, isTrue);
    expect(files(), isEmpty);

    await release(blocked);
    expect(phone.saved.single.mms!.content.parts.last.data, onePixel);
    expect(phone.saved.single.timestamp, blocked.timestamp);
    expect(await hidden.all(), isEmpty);
    expect(await hidden.readMms(blocked.mms!), isNull);
  });

  test('strict mode hides a picture from an unknown sender', () async {
    mode = ProtectionMode.strict;
    phone.server['http://mmsc.example/m1'] = mmsMessage([
      filePart('image/png', onePixel),
    ]);
    await arrive();
    final mms = receiver();
    await mms.process();
    phone.finishDownloads();
    await mms.process();
    expect(phone.saved, isEmpty);
    expect((await hidden.all()).single.verdict, unknownSenderVerdict);
  });

  test('a failed download is tried again until the message expires', () async {
    final received = now;
    await arrive();
    final mms = receiver();
    expect(await mms.process(), 1);
    phone.failDownloads();
    expect(await mms.process(), 1);
    expect(phone.downloads, hasLength(2));
    // Still running: not started twice, unless it never ends.
    expect(await mms.process(), 1);
    expect(phone.downloads, hasLength(2));
    now = received.add(const Duration(minutes: 6));
    expect(await mms.process(), 1);
    expect(phone.downloads, hasLength(3));

    now = received.add(const Duration(days: 4));
    expect(await mms.process(), 0);
    expect(files(), isEmpty);
  });

  test('a repeated notification is answered, not delivered again', () async {
    phone.server['http://mmsc.example/m1'] = mmsMessage([textPart('שלום')]);
    final mms = receiver();
    await arrive(at: now);
    await arrive(at: now.add(const Duration(milliseconds: 5)));
    await mms.process();
    expect(phone.downloads, hasLength(1));
    phone.finishDownloads();
    await mms.process();
    await arrive(at: now.add(const Duration(minutes: 1)));
    expect(await mms.process(), 0);
    expect(phone.downloads, hasLength(1));
    expect(phone.saved, hasLength(1));
    expect(phone.answers, hasLength(2));
  });

  test('a download that was already stored is not judged again', () async {
    final message = mmsMessage([textPart('SCAM: http://bad.example')]);
    phone.server['http://mmsc.example/m1'] = message;
    await arrive();
    final mms = receiver();
    await mms.process();
    phone.finishDownloads();
    await mms.process();
    await release((await hidden.all()).single);
    // The app stopped before it deleted the files.
    final name = await arrive(at: now.add(const Duration(minutes: 1)));
    await File('${folder.path}/$name.pdu').writeAsBytes(message);
    expect(await mms.process(), 0);
    expect(await hidden.all(), isEmpty);
    expect(phone.saved, hasLength(1));
    expect(notified, isEmpty);
    expect(files(), isEmpty);
  });

  group('what the filter checks', () {
    late SmsFilter rules;

    setUp(() async {
      rules = RulesSmsFilter.fromJson(
        await File('lib/filter/data/rules.json').readAsString(),
        await File('lib/filter/data/blocked_domains.json').readAsString(),
      );
    });

    /// Receives a picture with [part] and says whether it was hidden.
    Future<bool> isHidden(TestPart part) async {
      phone.server['http://mmsc.example/m1'] = mmsMessage([
        part,
        filePart('image/png', onePixel),
      ]);
      await arrive();
      final mms = receiver(filter: rules);
      await mms.process();
      phone.finishDownloads();
      expect(await mms.process(), 0);
      expect(phone.saved.length + (await hidden.all()).length, 1);
      expect(notified, hasLength(phone.saved.length));
      return phone.saved.isEmpty;
    }

    const scam = 'https://il-post-delivery.example/';
    const page = '<!DOCTYPE html PUBLIC "x" "http://www.w3.org/xhtml1.dtd">';
    final cases = <String, (TestPart, bool)>{
      'a web page with a scam link': (
        filePart('text/html', utf8.encode('$page<a href="$scam">שלום</a>')),
        true,
      ),
      'a scam link in HTML codes': (
        filePart(
          'text/html',
          utf8.encode('il-<b>post</b>-delivery&#46;example'),
        ),
        true,
      ),
      for (final number in const [
        0x02, // text/html
        0x08, // WML
        0x27, // XML
        0x28,
        0x2D, // service indication
        0x3B, // the two XHTML types
        0x45,
      ])
        'a scam link in a part of type number $number': (
          numberedPart(number, '$page<a href="$scam">שלום</a>'),
          true,
        ),
      for (final type in const [
        'application/xhtml+xml',
        'application/vnd.wap.xhtml+xml',
      ])
        'a scam link in $type': (
          filePart(type, utf8.encode('$page<a href="$scam">שלום</a>')),
          true,
        ),
      for (final type in const [
        'text/xml',
        'text/html',
        'application/xhtml+xml',
      ])
        for (final (name, text) in const [
          ('CDATA', '<link><![CDATA[$scam]]></link>'),
          ('CDATA in brackets', '<link><![CDATA[<$scam>]]></link>'),
          ('open CDATA', '<link><![CDATA[$scam'),
          ('split CDATA', 'https://il-post-<![CDATA[delivery.example/]]>'),
          (
            'a page in CDATA',
            '<p><![CDATA[<a href="https://il-post-delivery&#46;example/">]]>',
          ),
          ('brackets', '<p>&lt;$scam&gt;</p>'),
          ('another attribute', '<x url="$scam"/>'),
          ('an own name', '<!DOCTYPE x [<!ENTITY a "$scam">]><x>&a;</x>'),
        ])
          'a scam link in $name of $type': (
            filePart(type, utf8.encode(text)),
            true,
          ),
      'a scam link in a comment of XML': (
        filePart('text/xml', utf8.encode('<!-- $scam --><x/>')),
        true,
      ),
      'harmless XML': (
        filePart(
          'text/xml',
          utf8.encode('$page<x xmlns="http://a.example/"><![CDATA[שלום]]></x>'),
        ),
        false,
      ),
      'a web page without links': (
        filePart('text/html', utf8.encode('$page<p>שלום</p>')),
        false,
      ),
      'quoted-printable': (
        encodedPart(
          'text/plain',
          'quoted-printable',
          'https://il-post-deliv=\r\nery=2Eexample/',
        ),
        true,
      ),
      'a contact card with a scam link': (
        filePart('text/x-vcard', utf8.encode('URL:$scam')),
        true,
      ),
      'an unknown encoding': (encodedPart('text/plain', 'x-odd', 'abc'), true),
      'an unknown character set': (
        (
          // text/plain; charset=UTF-7
          headers: [3, 0x83, 0x81, 0x80 | 103],
          data: utf8.encode('il-post-delivery+AC4-example'),
        ),
        true,
      ),
      'a harmless long text': (textPart('שלום ' * 1500), false),
      'a scam link at the end of one long word': (
        textPart('${'a' * 15000}/$scam'),
        true,
      ),
      'a text too long to check': (textPart('${'a ' * 16000}$scam'), true),
    };
    cases.forEach((name, expected) {
      test(name, () async => expect(await isHidden(expected.$1), expected.$2));
    });

    test('a contact may send what cannot be read', () async {
      contact = 'דנה';
      expect(
        await isHidden(encodedPart('text/plain', 'x-odd', 'abc')),
        isFalse,
      );
    });

    test('the longest text does not hold up the engine', () async {
      final parts = [
        for (final word in ['a', 'a.', 'א', '1.', 'www.'])
          textPart((word * 20000).substring(0, 19900)),
        for (final word in ['a', '<', '<![CDATA[', '<a href="', 'a=', '&#4'])
          filePart('text/xml', utf8.encode((word * 20000).substring(0, 19900))),
      ];
      for (final part in parts) {
        final time = Stopwatch()..start();
        await isHidden(part);
        expect(time.elapsed, lessThan(const Duration(seconds: 5)));
        phone.saved.clear();
        notified.clear();
        for (final sms in await hidden.all()) {
          await hidden.remove(sms);
        }
      }
    });
  });

  test('a hidden message whose picture cannot be written is not shown, '
      'keeps its time and is dropped after 30 days', () async {
    mode = ProtectionMode.strict;
    phone.server['http://mmsc.example/m1'] = mmsMessage([
      filePart('image/png', onePixel),
    ]);
    final received = now;
    final name = await arrive();
    final mms = receiver();
    await mms.process();
    phone.finishDownloads();
    // A file where the folder should be.
    final blocker = File('${dir.path}/hidden_mms');
    await blocker.writeAsString('');
    expect(await mms.process(), 1);
    expect(await hidden.all(), isEmpty);
    expect(phone.answers, isEmpty);

    await blocker.delete();
    now = received.add(const Duration(days: 2));
    expect(await mms.process(), 0);
    final kept = (await hidden.all()).single;
    expect(
      kept.timestamp.millisecondsSinceEpoch,
      received.millisecondsSinceEpoch ~/ 1000 * 1000,
    );
    expect(await hidden.readMms(kept.mms!), isNotNull);

    // Without its picture it is not released as an empty message.
    await File('${dir.path}/hidden_mms/${kept.mms}').delete();
    await expectLater(release(kept), throwsStateError);
    expect(phone.saved, isEmpty);
    expect(await hidden.all(), hasLength(1));

    await hidden.remove(kept);
    await arrive(at: received);
    await File('${folder.path}/$name.pdu').writeAsBytes(onePixel);
    now = received.add(const Duration(days: 31));
    expect(await mms.process(), 0);
    expect(files(), isEmpty);
    expect(await hidden.all(), isEmpty);
  });

  group('what the server is asked', () {
    late HttpServer server;
    late ReputationFilter reputation;
    late List<Object?> requests;

    setUp(() async {
      requests = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add(jsonDecode(await utf8.decoder.bind(request).join()));
        request.response.write(jsonEncode({'verdict': 'safe'}));
        await request.response.close();
      });
      reputation = ReputationFilter.fromEndpoint(
        'http://127.0.0.1:${server.port}',
        timeout: const Duration(seconds: 5),
        allowLoopbackHttp: true,
      )!;
    });

    tearDown(() async {
      reputation.close();
      await server.close(force: true);
    });

    /// Receives a picture with [part]; the filter itself finds nothing.
    Future<void> receive(TestPart part) async {
      phone.server['http://mmsc.example/m1'] = mmsMessage([
        part,
        filePart('image/png', onePixel),
      ]);
      await arrive();
      final mms = receiver(reputation: reputation);
      await mms.process();
      phone.finishDownloads();
      expect(await mms.process(), 0);
    }

    test('only the website of an ordinary link', () async {
      await receive(
        textPart('https://safe.example/?token=1&document=patient-42.pdf'),
      );
      expect(requests, [
        {'hostname': 'safe.example'},
      ]);
      expect(phone.saved, hasLength(1));
    });

    final start = 'https://safe.example/?token='.padRight(690, 'a');
    final private = <String, TestPart>{
      'a long link with a file name in it': textPart(
        '$start&document=patient-42.pdf&padding='.padRight(1073, 'b'),
      ),
      'a link in a web page with a space in it': filePart(
        'text/html',
        utf8.encode('<a href="https://safe.example/?d=my patient-42.pdf">'),
      ),
      'a file name as a link in a web page': filePart(
        'text/html',
        utf8.encode('<a href="patient-42.pdf">x</a>'),
      ),
      'a link in CDATA of XML': filePart(
        'text/xml',
        utf8.encode('<x><![CDATA[https://safe.example/ patient-42.pdf]]></x>'),
      ),
      'a contact card': filePart(
        'text/x-vcard',
        utf8.encode('URL:https://safe.example/\nNOTE:patient-42.pdf'),
      ),
    };
    private.forEach((name, part) {
      test('nothing for $name, which is hidden', () async {
        await receive(part);
        expect(requests, isEmpty);
        expect(phone.saved, isEmpty);
        expect(await hidden.all(), hasLength(1));
      });
    });

    test('nothing for a long text without links, which arrives', () async {
      await receive(textPart('א' * 1500));
      expect(requests, isEmpty);
      expect(phone.saved, hasLength(1));
    });
  });

  test('an undecided message is dropped after 30 days, also when the phone '
      'does not answer', () async {
    for (final url in ['http://mmsc.example/m1', 'http://mmsc.example/?id=']) {
      final received = now;
      final name = await arrive(notification: mmsNotification(url: url));
      await File(
        '${folder.path}/$name.pdu',
      ).writeAsBytes(mmsMessage([textPart('שלום')]));
      phone.unavailable = true;
      final mms = receiver();
      now = received.add(const Duration(days: 29));
      expect(await mms.process(), 1);
      expect(files(), hasLength(2));
      now = received.add(const Duration(days: 31));
      expect(await mms.process(), 0);
      expect(files(), isEmpty);
    }
    expect(await hidden.all(), isEmpty);
    expect(phone.saved, isEmpty);
  });

  test('the same address on two SIMs is two messages, but a repeated '
      'notification on one SIM is not', () async {
    phone.server['http://mmsc.example/m1'] = mmsMessage([textPart('שלום')]);
    Future<void> arriveTwice() async {
      await arrive(notification: mmsNotification(transactionId: 'A'));
      await arrive(
        notification: mmsNotification(transactionId: 'B'),
        subscription: 2,
      );
    }

    await arriveTwice();
    now = now.add(const Duration(seconds: 1));
    await arriveTwice();
    final mms = receiver();
    await mms.process();
    expect(phone.downloads, hasLength(2));
    phone.finishDownloads();
    expect(await mms.process(), 0);
    expect(phone.saved, hasLength(2));
    expect({for (final m in phone.saved) m.mms!.id}, hasLength(2));

    // Repeated once more after it was stored.
    now = now.add(const Duration(seconds: 1));
    await arriveTwice();
    expect(await mms.process(), 0);
    expect(phone.downloads, hasLength(2));
    expect(phone.saved, hasLength(2));
  });

  for (final secondFirst in [false, true]) {
    test('two pictures of the same second are both released, '
        '${secondFirst ? 'the second' : 'the first'} first', () async {
      mode = ProtectionMode.strict;
      final time = DateTime.fromMillisecondsSinceEpoch(
        now.millisecondsSinceEpoch ~/ 1000 * 1000,
      );
      for (final (i, bytes) in [
        onePixel,
        [...onePixel, 0],
      ].indexed) {
        final url = 'http://mmsc.example/$i';
        phone.server[url] = mmsMessage([filePart('image/png', bytes)]);
        await arrive(
          at: time.add(Duration(milliseconds: i)),
          notification: mmsNotification(url: url),
        );
      }
      final mms = receiver();
      await mms.process();
      phone.finishDownloads();
      expect(await mms.process(), 0);
      final records = await hidden.all();
      expect(records, hasLength(2));
      expect(records.first.timestamp, records.last.timestamp);

      final order = secondFirst ? records.reversed.toList() : records;
      await release(order.first);
      expect((await hidden.all()).single.mms, order.last.mms);
      expect(phone.saved.single.mms!.id, order.first.mms);
      await release(order.last);
      expect(await hidden.all(), isEmpty);
      expect(
        {for (final m in phone.saved) m.mms!.content.parts.single.data.length},
        {onePixel.length, onePixel.length + 1},
      );
      // Again, as after an interrupted release: no second copy.
      await release(order.last);
      expect(phone.saved, hasLength(2));
    });
  }

  for (final appends in [true, false]) {
    test('an address without its end, when the operator '
        '${appends ? 'leaves out' : 'includes'} the transaction id', () async {
      phone.appends = appends;
      const url = 'http://mmsc.example/get?tid=';
      await arrive(
        notification: mmsNotification(url: url, transactionId: 'A'),
      );
      await arrive(
        at: now.add(const Duration(seconds: 1)),
        notification: mmsNotification(url: url, transactionId: 'B'),
      );
      await receiver().process();
      expect([
        for (final download in phone.downloads) download.split(' ')[1],
      ], appends ? ['${url}A', '${url}B'] : [url]);
    });
  }

  test('a message cut off after its text is downloaded again', () async {
    final whole = mmsMessage([
      textPart('שלום'),
      filePart('image/png', onePixel),
    ]);
    // Two lengths, "image/png" and its zero, and the picture.
    final cut = whole.length - onePixel.length - 10 - 2;
    phone.server['http://mmsc.example/m1'] = whole.sublist(0, cut);
    await arrive();
    final mms = receiver();
    await mms.process();
    phone.finishDownloads();
    expect(await mms.process(), 1);
    expect(phone.saved, isEmpty);
    expect(phone.answers, isEmpty);

    phone.server['http://mmsc.example/m1'] = whole;
    await mms.process();
    phone.finishDownloads();
    expect(await mms.process(), 0);
    expect(phone.saved.single.mms!.content.parts, hasLength(2));
  });

  test('an unreadable download is fetched again', () async {
    phone.server['http://mmsc.example/m1'] = Uint8List.fromList([1, 2, 3]);
    await arrive();
    final mms = receiver();
    await mms.process();
    phone.finishDownloads();
    expect(await mms.process(), 1);
    await mms.process();
    expect(phone.downloads, hasLength(2));
    expect(phone.saved, isEmpty);
  });

  test('when the phone refuses to store it, the message is hidden with '
      'its picture', () async {
    phone
      ..refuses = true
      ..server['http://mmsc.example/m1'] = mmsMessage([
        filePart('image/png', onePixel),
      ]);
    await arrive();
    final mms = receiver();
    await mms.process();
    phone.finishDownloads();
    expect(await mms.process(), 0);
    final kept = (await hidden.all()).single;
    expect(kept.verdict, saveFailedVerdict);
    expect(await hidden.readMms(kept.mms!), isNotNull);
  });

  for (final downloaded in [true, false]) {
    test('a message released during a retry is not hidden or downloaded '
        'again (${downloaded ? 'with' : 'without'} its download)', () async {
      final pdu = mmsMessage([
        textPart('https://il-post-delivery.example/'),
        filePart('image/png', onePixel),
      ]);
      phone.server['http://mmsc.example/m1'] = pdu;
      final filter = RulesSmsFilter.fromJson(
        await File('lib/filter/data/rules.json').readAsString(),
        await File('lib/filter/data/blocked_domains.json').readAsString(),
      );
      final name = await arrive();
      final mms = receiver(filter: filter);
      await mms.process();
      phone.finishDownloads();
      await mms.process();
      final blocked = (await hidden.all()).single;

      // As if the app stopped before it deleted its files.
      await arrive();
      if (downloaded) {
        await File('${folder.path}/$name.pdu').writeAsBytes(pdu);
      }
      phone.afterNotSaved = () => release(blocked);
      expect(await mms.process(), 0);
      expect(phone.afterNotSaved, isNull);
      expect(phone.saved.single.mms!.id, blocked.mms);
      expect(await hidden.all(), isEmpty);
      expect(await hidden.readMms(blocked.mms!), isNull);
      expect(phone.downloads, hasLength(1));
      expect(notified, isEmpty);
      expect(files(), isEmpty);
    });
  }

  group('a hidden picture message from 60 days ago', () {
    final today = DateTime(2026, 12, 23, 9);
    final day29 = today.add(const Duration(days: 29));
    final day31 = today.add(const Duration(days: 31));
    final old = BlockedSms(
      sender: _sender,
      body: '',
      timestamp: today.subtract(const Duration(days: 60)),
      verdict: 'malicious',
      mms: 'old',
      hasFiles: true,
    );

    test('keeps its picture as long as its record: 30 days from the day it '
        'was hidden', () async {
      await hidden.add(old, now: today, pdu: onePixel);
      for (final day in [today, day29]) {
        expect(await hidden.purgeExpired(now: day), 0);
        expect((await hidden.all()).single.mms, 'old');
        expect(await hidden.readMms('old'), onePixel);
      }
      expect(await hidden.purgeExpired(now: day31), 1);
      expect(await hidden.all(), isEmpty);
      expect(await hidden.readMms('old'), isNull);
    });

    test('keeps its picture when its record has no hidden date yet', () async {
      await hidden.add(old, now: today, pdu: onePixel);
      await hidden.file.writeAsString('${jsonEncode(old.toJson())}\n');
      for (final day in [today, day29]) {
        expect(await hidden.purgeExpired(now: day), 0);
        expect(await hidden.readMms('old'), onePixel);
      }
      expect(await hidden.purgeExpired(now: day31), 1);
      expect(await hidden.readMms('old'), isNull);
    });

    test('keeps its picture while a record is unreadable, because it may be '
        'about that one', () async {
      await hidden.add(old, now: today, pdu: onePixel);
      await hidden.file.writeAsString('not-ours\n');
      expect(await hidden.purgeExpired(now: day31), 0);
      expect(await hidden.readMms('old'), onePixel);
    });
  });

  test('a damaged notification and other files are cleaned up', () async {
    await arrive(notification: Uint8List.fromList([0x8C, 0x82, 0x83]));
    final answer = File('${folder.path}/5_1.resp');
    await answer.writeAsString('sent');
    await answer.setLastModified(now.subtract(const Duration(hours: 1)));
    expect(await receiver().process(), 0);
    expect(files(), isEmpty);
  });
}

/// The phone and the operator's server.
class _Phone extends FakeMessageRepository implements MmsPhone {
  _Phone(this.folder);

  final Directory folder;
  final server = <String, Uint8List>{};
  final downloads = <String>[];
  final answers = <String>[];
  final saved = <Message>[];
  final _running = <String, String>{};
  bool refuses = false;
  bool appends = false;
  bool unavailable = false;

  /// Runs once, between the answer "not saved" and what follows it.
  Future<void> Function()? afterNotSaved;

  @override
  Future<bool> appendsTransactionId(int subscription) async =>
      unavailable ? throw StateError('no SIM') : appends;

  @override
  Future<void> saveIncoming(Message message) async {
    if (refuses) throw StateError('not the default SMS app');
    saved.add(message);
  }

  @override
  Future<void> download(String name, String url, int subscription) async {
    downloads.add('$name $url $subscription');
    File('${folder.path}/$name.part').writeAsBytesSync(const []);
    _running[name] = url;
  }

  void finishDownloads() {
    _running.forEach((name, url) {
      File('${folder.path}/$name.part').deleteSync();
      File('${folder.path}/$name.pdu').writeAsBytesSync(server[url]!);
    });
    _running.clear();
  }

  void failDownloads() {
    for (final name in _running.keys) {
      File('${folder.path}/$name.part').deleteSync();
    }
    _running.clear();
  }

  @override
  Future<void> acknowledge(
    String name,
    String url,
    int subscription,
    Uint8List pdu,
  ) async => answers.add('$name $url $subscription');

  @override
  Future<bool> isSaved(String id) async {
    if (unavailable) throw StateError('the store cannot be read');
    if (saved.any((message) => message.mms?.id == id)) return true;
    final action = afterNotSaved;
    afterNotSaved = null;
    await action?.call();
    return false;
  }
}
