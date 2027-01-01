// What the guardian gets when the user asks about a message (issue #232).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/filter/link_finder.dart';
import 'package:safesms/guardian/guardian.dart';
import 'package:safesms/guardian/guardian_question.dart';
import 'package:safesms/sms/fake_message_repository.dart';

const _dana = Contact(name: 'Dana', number: '+972500000201');
const _gil = Contact(name: 'Gil', number: '+972500000202');

class _Messages extends FakeMessageRepository {
  final sent = <(String, String)>[];

  @override
  Future<void> send(String address, String body) async =>
      sent.add((address, body));
}

void main() {
  group('no link can be tapped', () {
    const cases = {
      'לשלם https://post.example/pay.': 'לשלם post[.]example/pay.',
      'www.bank.example': 'www[.]bank[.]example',
      'bank.example:8080/a.b?c=d.e': 'bank[.]example:8080/a[.]b?c=d[.]e',
      'HTTPS://Evil.Example': 'Evil[.]Example',
      'http://localhost/x': 'localhost/x',
      'http://192.168.1.10/a': '192[.]168[.]1[.]10/a',
      '1.2.3.4': '1[.]2[.]3[.]4',
      '3.90/evil.example': '3[.]90/evil[.]example',
      'hthttps://tps://evil.example': 'https[:]//evil[.]example',
      'intent://scan/#x': 'intent[:]//scan/#x',
      'info@bank.example': 'info@bank[.]example',
      'пример.рф': 'пример[.]рф',
      'קישור.קום': 'קישור[.]קום',
      'evil\u3002example': 'evil[.]example',
      'evil.\u200bexample': 'evil[.]\u200bexample',
      'first.example, second.example\nthird.example':
          'first[.]example, second[.]example\nthird[.]example',
    };
    for (final MapEntry(key: body, value: question) in cases.entries) {
      test(body, () {
        expect(guardianQuestion(body), question);
        expect(findLinkHosts(question), isEmpty);
        expect(hasUnreadableLink(question), isFalse);
      });
    }
  });

  test('everything else stays as it is', () {
    for (final body in [
      'שלום. מה נשמע?',
      'רגע... מה?',
      'המחיר 3.90 ₪, עד 1.1.2027.',
      'حسابك موقوف. اتصل بنا',
      'post[.]example/pay',
      'Two\nlines',
    ]) {
      expect(guardianQuestion(body), body);
    }
  });

  group('asking', () {
    late Directory dir;
    late GuardianStore store;
    late _Messages messages;
    late GuardianController controller;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('safesms_question');
      store = GuardianStore(File('${dir.path}/${GuardianStore.fileName}'));
      messages = _Messages();
      controller = GuardianController(store, messages);
    });
    tearDown(() => dir.delete(recursive: true));

    test('sends one SMS with the text, to the guardian only', () async {
      await store.write(_dana);
      await controller.ask(_dana, 'לשלם https://post.example/pay');
      expect(messages.sent, [(_dana.number, 'לשלם post[.]example/pay')]);
    });

    test('sends nothing to someone who is not the guardian', () async {
      await expectLater(controller.ask(_dana, 'שלום'), throwsStateError);
      await store.write(_dana);
      await expectLater(controller.ask(_gil, 'שלום'), throwsStateError);
      expect(messages.sent, isEmpty);
    });
  });
}
