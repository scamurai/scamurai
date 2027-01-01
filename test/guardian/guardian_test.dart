import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/guardian/guardian.dart';
import 'package:safesms/sms/confirmed_send.dart';

import '../phone_messages.dart';

const _dana = Contact(name: 'דנה', number: '050-000-0201');
const _gil = Contact(name: 'Gil', number: '+972500000202');

void main() {
  late Directory dir;
  late File file;
  late GuardianStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safesms_guardian');
    file = File('${dir.path}/${GuardianStore.fileName}');
    store = GuardianStore(file);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<(String, String)?> saved() async {
    final guardian = await GuardianStore(File(file.path)).read();
    return guardian == null ? null : (guardian.name, guardian.number);
  }

  group('the store', () {
    test('has no guardian at first', () async => expect(await saved(), isNull));

    test('remembers the guardian after a restart', () async {
      await store.write(_dana);
      expect(await saved(), ('דנה', '050-000-0201'));
    });

    test('remembers in which language they were told', () async {
      expect(await store.language(), 'he');
      await store.write(_dana, language: 'ar');
      expect(await GuardianStore(File(file.path)).language(), 'ar');
      await store.write(_gil);
      expect(await store.language(), 'he');
      await file.writeAsString('{');
      expect(await store.language(), 'he');
    });

    test('keeps only one guardian', () async {
      await store.write(_dana);
      await store.write(_gil);
      expect(await saved(), ('Gil', '+972500000202'));
      expect(dir.listSync(), hasLength(1));
    });

    test('forgets the guardian, also when there is none', () async {
      await store.write(_dana);
      await store.clear();
      expect(await saved(), isNull);
      await store.clear();
      expect(dir.listSync(), isEmpty);
    });

    test('a damaged file is no guardian', () async {
      for (final content in [
        '',
        '{',
        '[]',
        '{}',
        '{"name":"Dana"}',
        '{"name":"Dana","number":5}',
        '{"name":"Dana","number":" "}',
      ]) {
        await file.writeAsString(content);
        expect(await store.read(), isNull, reason: content);
      }
      await file.writeAsBytes([0xff, 0xfe]);
      expect(await store.read(), isNull);
    });
  });

  group('the controller', () {
    test('names the guardian and sends them one SMS', () async {
      final messages = PhoneMessages();
      await GuardianController(store, messages).name(_gil, firstSms: 'hello');
      expect(await saved(), ('Gil', '+972500000202'));
      final sent = await messages.messages('+972500000202');
      expect(sent.map((m) => (m.body, m.isIncoming)), [('hello', false)]);
    });

    test('nobody is a guardian when the phone does not take the SMS', () async {
      final messages = PhoneMessages()..broken = true;
      await expectLater(
        GuardianController(store, messages).name(_gil, firstSms: 'hello'),
        throwsStateError,
      );
      expect(await saved(), isNull);
      expect(dir.listSync(), isEmpty);
    });

    test('nobody is a guardian when the SMS does not go out', () async {
      final messages = PhoneMessages()..signal = false;
      await expectLater(
        GuardianController(store, messages).name(_gil, firstSms: 'hello'),
        throwsA(isA<SmsNotSent>()),
      );
      expect(messages.sent, hasLength(1));
      expect(await saved(), isNull);
      expect(dir.listSync(), isEmpty);
    });

    test('nobody is a guardian before the SMS went out', () async {
      final messages = PhoneMessages()..slow = Completer();
      final guardian = GuardianController(store, messages);
      final naming = guardian.name(_gil, firstSms: 'hello');
      while (messages.sent.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(await saved(), isNull);
      messages.slow!.complete();
      await naming;
      expect(await saved(), ('Gil', '+972500000202'));
    });

    test('nothing is sent when the guardian cannot be saved', () async {
      await Directory('${file.path}.tmp').create();
      final messages = PhoneMessages();
      await expectLater(
        GuardianController(store, messages).name(_gil, firstSms: 'hello'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await messages.messages('+972500000202'), isEmpty);
    });

    test('removing sends nothing', () async {
      final messages = PhoneMessages();
      final guardian = GuardianController(store, messages);
      await guardian.name(_gil, firstSms: 'hello');
      await guardian.remove();
      expect(await guardian.read(), isNull);
      expect(await messages.messages('+972500000202'), hasLength(1));
    });
  });
}
