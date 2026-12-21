import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/protection_mode.dart';

void main() {
  late Directory dir;
  late File file;
  late ProtectionModeStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_mode');
    file = File('${dir.path}/${ProtectionModeStore.fileName}');
    store = ProtectionModeStore(file);
  });
  tearDown(() => dir.delete(recursive: true));

  test('nothing is chosen at first', () async {
    expect(await store.read(), isNull);
  });

  for (final mode in ProtectionMode.values) {
    test('${mode.name} is remembered after a restart', () async {
      await store.write(mode);
      expect(await ProtectionModeStore(File(file.path)).read(), mode);
    });
  }

  test('the choice can be changed, and another reader sees it', () async {
    final background = ProtectionModeStore(File(file.path));
    await store.write(ProtectionMode.filter);
    expect(await background.read(), ProtectionMode.filter);
    await store.write(ProtectionMode.strict);
    expect(await background.read(), ProtectionMode.strict);
    expect(dir.listSync(), hasLength(1));
  });

  test('a damaged or unknown setting counts as not chosen', () async {
    for (final content in ['', '{', '[]', '{}', '{"mode":1}', '{"mode":"x"}']) {
      await file.writeAsString(content);
      expect(await store.read(), isNull, reason: content);
    }
    await file.writeAsBytes([0xff, 0xfe]);
    expect(await store.read(), isNull);
  });

  test('a failed save throws and keeps the old choice', () async {
    await store.write(ProtectionMode.strict);
    await Directory('${file.path}.tmp').create();
    await expectLater(
      store.write(ProtectionMode.filter),
      throwsA(isA<FileSystemException>()),
    );
    expect(await store.read(), ProtectionMode.strict);
  });

  test('of two saves at the same moment, the last one stays', () async {
    for (var i = 0; i < 50; i++) {
      final first = ProtectionMode.values[i % 2];
      final last = ProtectionMode.values[(i + 1) % 2];
      await Future.wait([
        store.write(first),
        ProtectionModeStore(File(file.path)).write(last),
      ]);
      expect(await store.read(), last);
    }
  });

  test('a save after a failed one still works', () async {
    final blocker = Directory('${file.path}.tmp');
    await blocker.create();
    await expectLater(
      store.write(ProtectionMode.filter),
      throwsA(isA<FileSystemException>()),
    );
    await blocker.delete();
    await store.write(ProtectionMode.strict);
    expect(await store.read(), ProtectionMode.strict);
  });
}
