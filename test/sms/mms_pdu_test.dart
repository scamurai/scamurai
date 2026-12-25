import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/mms_pdu.dart';

import 'mms_test_data.dart';

void main() {
  test('reads the notification', () {
    final notification = readMmsNotification(mmsNotification())!;
    expect(notification.contentLocation, 'http://mmsc.example/m1');
    expect(notification.transactionId, 'T1');
    expect(notification.sender, '+972500000001');
    expect(notification.expiresAfter, const Duration(days: 3));
  });

  test('a delivery report is not a notification', () {
    expect(readMmsNotification(Uint8List.fromList([0x8C, 0x86])), isNull);
  });

  test('reads the sender, subject, text and picture', () {
    final layout = filePart('application/smil', utf8.encode('<smil/>'));
    final mms = readMms(
      mmsMessage([
        layout,
        textPart('שבת שלום 😀'),
        filePart('image/png', onePixel),
      ], subject: 'מהנכדים'),
    );
    expect(mms.sender, '+972500000001');
    expect(mms.text, 'מהנכדים\nשבת שלום 😀');
    expect(mms.hasFiles, isTrue);
    expect(mms.parts, hasLength(3));
    expect(mms.parts[1].contentId, '<text>');
    expect(mms.parts[1].name, 'text.txt');
    expect(mms.parts[2].type, 'image/png');
    expect(mms.parts[2].data, onePixel);
  });

  test('a message with only text has no files', () {
    final mms = readMms(mmsMessage([textPart('שלום')], sender: null));
    expect(mms.hasFiles, isFalse);
    expect(mms.sender, isNull);
  });

  test('finds the text in a multipart inside the message', () {
    final inner = filePart('multipart/alternative', mmsParts([textPart('כן')]));
    expect(readMms(mmsMessage([inner])).text, 'כן');
  });

  test('reads UTF-16 and base64 parts', () {
    final mms = readMms(
      mmsMessage([
        (
          // text/plain; charset=iso-10646-ucs-2
          headers: [5, 0x83, 0x81, 2, 0x03, 0xE8],
          data: [0x05, 0xD0, 0x05, 0xD1],
        ),
        (
          headers: [
            ...utf8.encode('image/png'),
            0,
            ...utf8.encode('Content-Transfer-Encoding'),
            0,
            ...utf8.encode('base64'),
            0,
          ],
          data: utf8.encode(base64.encode(onePixel)),
        ),
      ]),
    );
    expect(mms.text, 'אב');
    expect(mms.parts.last.data, onePixel);
  });

  test('damaged input is always a FormatException', () {
    final whole = mmsMessage([
      textPart('שלום'),
      filePart('image/png', onePixel),
    ]);
    final random = Random(127);
    for (var i = 0; i < 20000; i++) {
      final bytes = Uint8List.fromList(
        whole.sublist(0, random.nextInt(whole.length) + 1),
      );
      for (var change = random.nextInt(4); change > 0; change--) {
        bytes[random.nextInt(bytes.length)] = random.nextInt(256);
      }
      for (final read in [readMms, readMmsNotification]) {
        try {
          read(bytes);
        } on FormatException {
          // Expected.
        }
      }
    }
  });

  test('writes the answer to the operator', () {
    expect(writeMmsReceived('T1'), [
      0x8C, 0x83, 0x98, 0x54, 0x31, 0x00, 0x8D, 0x92, 0x95, 0x81, //
    ]);
  });
}
