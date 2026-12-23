import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/fake_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/sms/blocked_senders.dart';

void main() {
  late BlockedSendersStore store;

  setUp(() {
    final folder = Directory.systemTemp.createTempSync('blocked');
    addTearDown(() => folder.deleteSync(recursive: true));
    store = BlockedSendersStore(File('${folder.path}/files/blocked.json'));
  });

  Verdict decide(String sender, {bool isContact = false}) =>
      BlockedSendersFilter(FakeSmsFilter(), store).decide(
        Sms(
          sender: sender,
          body: 'שלום',
          timestamp: DateTime(2026),
          isContact: isContact,
        ),
      );

  test('hides a blocked sender in any spelling, also a contact', () {
    expect(decide('+972500000888'), Verdict.safe);
    store.block('050-000-0888');
    expect(decide('+972500000888'), Verdict.malicious);
    expect(decide('+972500000888', isContact: true), Verdict.malicious);
    expect(decide('+972500000889'), Verdict.safe);

    store.unblock('+972500000888');
    expect(decide('+972500000888'), Verdict.safe);
  });

  test('a damaged or unreadable list does not stop messages', () {
    store.block('x');
    store.file.writeAsBytesSync([0xff, 0x00]);
    expect(decide('x'), Verdict.safe);
    store.file.deleteSync();
    Directory(store.file.path).createSync();
    expect(decide('x'), Verdict.safe);
  });
}
