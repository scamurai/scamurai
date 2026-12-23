import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/hidden_messages.dart';
import 'package:safesms/sms/hidden_store.dart';

void main() {
  test('only messages the filter judged safe open without a PIN', () {
    for (final verdict in ['unknown_sender', 'save_failed']) {
      expect(HiddenGroup.of(verdict), HiddenGroup.unknownSenders);
    }
    for (final verdict in [
      'malicious',
      'suspicious',
      'error',
      'timeout',
      'unknown',
      'a later version',
    ]) {
      expect(HiddenGroup.of(verdict), HiddenGroup.blockedAsScam);
    }
  });

  // In this order: once served, the port stays registered.
  test('gives up when the background engine does not start', () async {
    const messages = BackgroundHiddenMessages(timeout: Duration.zero);
    await expectLater(messages.all(), throwsException);
  });

  test('releases a message through the port', () async {
    final dir = await Directory.systemTemp.createTemp('safesms_hidden');
    addTearDown(() => dir.delete(recursive: true));
    final store = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    final first = BlockedSms(
      sender: 'Clinic',
      body: 'תור מחר',
      timestamp: DateTime(2026, 12, 13, 9, 0, 0, 7),
      verdict: 'unknown_sender',
    );
    final second = BlockedSms(
      sender: 'Clinic',
      body: 'another',
      timestamp: DateTime(2026, 12, 13, 10),
      verdict: 'unknown_sender',
    );
    await store.add(first);
    await store.add(second);
    serveHiddenMessages(store, release: store.remove);

    const messages = BackgroundHiddenMessages();
    await messages.release(first);
    expect((await messages.all()).single.body, 'another');
  });

  test('reads the store through the port, and says when it cannot', () async {
    final dir = await Directory.systemTemp.createTemp('safesms_hidden');
    addTearDown(() => dir.delete(recursive: true));
    final store = HiddenStore(File('${dir.path}/${HiddenStore.fileName}'));
    final sent = BlockedSms(
      sender: '+972500000001',
      body: 'שלמו http://bad.example',
      timestamp: DateTime(2026, 12, 13, 9),
      verdict: 'malicious',
    );
    await store.add(sent);
    serveHiddenMessages(store, release: (sms) async => throw StateError('no'));

    const messages = BackgroundHiddenMessages();
    final read = await messages.all();
    expect(read.single.toJson(), sent.toJson());

    await expectLater(messages.release(sent), throwsStateError);

    await store.file.writeAsString('{damaged\n');
    await expectLater(messages.all(), throwsStateError);
  });
}
