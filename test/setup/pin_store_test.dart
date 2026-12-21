import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/setup/pin_store.dart';

void main() {
  late Directory dir;
  late File file;
  late DateTime now;
  late PinStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_pin');
    file = File('${dir.path}/${PinStore.fileName}');
    now = DateTime(2026, 12, 21, 20);
    store = PinStore(file, now: () => now);
  });
  tearDown(() => dir.delete(recursive: true));

  test('there is no PIN at first', () async {
    expect(await store.isSet(), isFalse);
    expect(await store.check('1234'), PinCheck.wrong);
  });

  test('only the right PIN is correct, also after a restart', () async {
    await store.set('0123');
    final restarted = PinStore(File(file.path), now: () => now);
    expect(await restarted.isSet(), isTrue);
    expect(await restarted.check('3210'), PinCheck.wrong);
    expect(await restarted.check('123'), PinCheck.wrong);
    expect(await restarted.check('0123'), PinCheck.correct);
  });

  test('a PIN has 4 digits', () {
    for (final bad in ['', '123', '12345', '12a4', ' 123']) {
      expect(PinStore.isValid(bad), isFalse, reason: bad);
      expect(() => store.set(bad), throwsArgumentError);
    }
  });

  test('the PIN itself is not stored, and equal PINs look different', () async {
    await store.set('4821');
    final first = await file.readAsString();
    expect(first, isNot(contains('4821')));
    await store.set('4821');
    expect(await file.readAsString(), isNot(first));
  });

  // Checked against Python's hashlib.pbkdf2_hmac.
  test('the hash is PBKDF2 with HMAC-SHA-256', () async {
    await file.writeAsString(
      jsonEncode({
        'salt': base64Encode(utf8.encode('salt')),
        'hash': 'Alv4RqSGkwQKLCiemtQPQFUd0g1Qkf/PAx5QrqbbaIY=',
        'rounds': 2,
        'failures': 0,
      }),
    );
    expect(await store.check('1234'), PinCheck.correct);
  });

  test('five wrong tries lock for a minute, also after a restart', () async {
    await store.set('1234');
    for (var i = 0; i < PinStore.maxFailures - 1; i++) {
      expect(await store.check('0000'), PinCheck.wrong);
    }
    expect(await store.check('0000'), PinCheck.locked);
    final restarted = PinStore(File(file.path), now: () => now);
    expect(await restarted.check('1234'), PinCheck.locked);

    now = now.add(PinStore.lockTime);
    expect(await store.check('0000'), PinCheck.locked);
    now = now.add(PinStore.lockTime);
    expect(await store.check('1234'), PinCheck.correct);
    // The right PIN clears the count.
    expect(await store.check('0000'), PinCheck.wrong);
  });

  test('turning the clock back does not lock for longer', () async {
    await store.set('1234');
    for (var i = 0; i < PinStore.maxFailures; i++) {
      await store.check('0000');
    }
    now = now.subtract(const Duration(days: 1));
    expect(await store.check('1234'), PinCheck.correct);
  });

  test('a damaged file counts as no PIN', () async {
    for (final content in ['', '{}', '[]', '{"salt":1}']) {
      await file.writeAsString(content);
      expect(await store.isSet(), isFalse, reason: content);
    }
    await store.set('1234');
    expect(await store.check('1234'), PinCheck.correct);
  });
}
