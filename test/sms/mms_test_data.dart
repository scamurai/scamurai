import 'dart:convert';
import 'dart:typed_data';

/// Builds the binary messages an operator sends, for the MMS tests.

List<int> _text(String text) => [...utf8.encode(text), 0];

List<int> _block(List<int> bytes) => bytes.length < 31
    ? [bytes.length, ...bytes]
    : [31, ..._uintvar(bytes.length), ...bytes];

List<int> _uintvar(int value) => [
  if (value >= 1 << 14) 0x80 | (value >> 14),
  if (value >= 1 << 7) 0x80 | ((value >> 7) & 0x7F),
  value & 0x7F,
];

/// Text with its character set: UTF-8.
List<int> _encoded(String text) => _block([0x80 | 106, ..._text(text)]);

List<int> _from(String? sender) => [
  0x89,
  ..._block(sender == null ? [0x81] : [0x80, ..._encoded(sender)]),
];

/// The notification that a message waits at [url].
Uint8List mmsNotification({
  String url = 'http://mmsc.example/m1',
  String? sender = '+972500000001/TYPE=PLMN',
  String transactionId = 'T1',
  Duration expiresAfter = const Duration(days: 3),
}) {
  final seconds = expiresAfter.inSeconds;
  return Uint8List.fromList([
    0x8C, 0x82, // m-notification-ind
    0x98, ..._text(transactionId),
    0x8D, 0x92,
    ..._from(sender),
    0x8A, 0x80, // class: personal
    0x8E, 0x02, 0x10, 0x00, // size
    0x88,
    ..._block([
      0x81,
      ..._block([seconds >> 16, (seconds >> 8) & 0xFF, seconds & 0xFF]),
    ]),
    0x83, ..._text(url),
  ]);
}

/// One part of [mmsMessage]: its headers and its bytes.
typedef TestPart = ({List<int> headers, List<int> data});

/// A UTF-8 text.
TestPart textPart(String text) => (
  headers: [
    ..._block([0x83, 0x81, 0x80 | 106, 0x85, ..._text('text.txt')]),
    0xC0,
    ..._text('"<text>'),
  ],
  data: utf8.encode(text),
);

/// A file with the content type [type].
TestPart filePart(String type, List<int> data) =>
    (headers: _text(type), data: data);

/// A part whose type is sent as its number in one byte.
TestPart numberedPart(int type, String text) =>
    (headers: [0x80 | type], data: utf8.encode(text));

/// A part of [type] whose bytes are written as [encoding].
TestPart encodedPart(String type, String encoding, String data) => (
  headers: [
    ..._text(type),
    ..._text('Content-Transfer-Encoding'),
    ..._text(encoding),
  ],
  data: utf8.encode(data),
);

/// A downloaded message with [parts].
Uint8List mmsMessage(
  List<TestPart> parts, {
  String? sender = '+972500000001/TYPE=PLMN',
  String? subject,
}) => Uint8List.fromList([
  0x8C, 0x84, // m-retrieve-conf
  0x98, ..._text('T1'),
  0x8D, 0x92,
  0x85, 0x04, 0x69, 0x4A, 0x80, 0x00, // date
  ..._from(sender),
  0x97, ..._encoded('+972500000009/TYPE=PLMN'),
  if (subject != null) ...[0x96, ..._encoded(subject)],
  ..._text('X-Operator'), ..._text('its own field'),
  0x84, ..._block([0xB3, 0x89, ..._text('application/smil')]),
  ...mmsParts(parts),
]);

/// The content after the headers.
List<int> mmsParts(List<TestPart> parts) => [
  ..._uintvar(parts.length),
  for (final part in parts) ...[
    ..._uintvar(part.headers.length),
    ..._uintvar(part.data.length),
    ...part.headers,
    ...part.data,
  ],
];

/// The smallest picture: one pixel, PNG.
final onePixel = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
  'WjR9awAAAABJRU5ErkJggg==',
);
