import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FakeContactsRepository', () {
    final contacts = FakeContactsRepository();

    test('empty search lists everyone', () async {
      expect(await contacts.search(''), hasLength(5));
    });

    test('finds by part of the name', () async {
      final names = (await contacts.search('מיכ')).map((c) => c.name);
      expect(names, ['מיכל', 'מיכאל כהן']);
    });

    test('finds Arabic names', () async {
      final found = await contacts.search('أحم');
      expect(found.single.name, 'أحمد');
    });

    test('finds by digits of the number', () async {
      final found = await contacts.search('0003');
      expect(found.single.name, 'רחל');
    });
  });

  group('AndroidContactsRepository', () {
    const channel = MethodChannel(AndroidContactsRepository.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('reads the native rows', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.arguments, {'query': 'רח'});
        return [
          {'name': 'רחל', 'number': '+972500000003'},
        ];
      });
      final found = await const AndroidContactsRepository().search('רח');
      expect(found.single.number, '+972500000003');
    });

    test('no permission gives an empty list', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'SecurityException');
      });
      expect(await const AndroidContactsRepository().search('x'), isEmpty);
    });
  });
}
