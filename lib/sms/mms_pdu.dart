/// Reads and writes the binary messages (PDUs) of the MMS protocol.
///
/// Written from the public specifications: OMA MMS Encapsulation (the fields)
/// and WAP-230 WSP (how a value is encoded). Only what receiving needs: the
/// notification that a message waits, the message itself, and the answer that
/// it was downloaded. Pure Dart, so it is tested without a phone.
library;

import 'dart:convert';
import 'dart:typed_data';

/// The notification that an MMS waits on the operator's server.
class MmsNotification {
  /// Creates a notification.
  const MmsNotification({
    required this.contentLocation,
    required this.transactionId,
    this.sender,
    this.expiresAfter,
    this.expiresAt,
  });

  /// The address to download the message from.
  final String contentLocation;

  /// Names this delivery in the answer to the operator.
  final String transactionId;

  /// Who sent it, or null when the operator does not say.
  final String? sender;

  /// How long after the notification the server deletes the message.
  final Duration? expiresAfter;

  /// When the server deletes it; the operator sends this or [expiresAfter].
  final DateTime? expiresAt;
}

/// A downloaded MMS.
class MmsContent {
  /// Creates the content.
  const MmsContent({this.sender, this.subject = '', this.parts = const []});

  /// Who sent it, or null when the message does not say.
  final String? sender;

  /// The subject line, or empty.
  final String subject;

  /// Texts, pictures and other files, in order.
  final List<MmsPart> parts;

  /// Everything there is to read: the subject and the texts, one under the
  /// other. The filter checks this and the conversation shows it.
  /// `MmsStore.kt` builds the same text from the phone's message store.
  String get text => [
    subject,
    for (final part in parts)
      if (part.isText) part.text,
  ].where((text) => text.isNotEmpty).join('\n');

  /// Whether there is anything besides text, such as a picture.
  bool get hasFiles => parts.any((part) => !part.isText && !part.isLayout);
}

/// One text, picture or other file of an MMS.
class MmsPart {
  /// Creates a part.
  const MmsPart({
    required this.type,
    required this.data,
    this.charset,
    this.name,
    this.contentId,
    this.contentLocation,
  });

  /// Its content type in lower case, such as `image/jpeg`.
  final String type;

  /// The bytes.
  final Uint8List data;

  /// The IANA number of a text's character set, when given.
  final int? charset;

  /// File name, when given.
  final String? name;

  /// How the layout part refers to this one, when given.
  final String? contentId;

  /// Another way to refer to it, when given.
  final String? contentLocation;

  /// Whether this is text to read.
  bool get isText => type == 'text/plain';

  /// Whether this only says how a slide show places the other parts.
  bool get isLayout => type == 'application/smil';

  /// The bytes as text.
  String get text => _decodeText(data, charset);
}

/// Reads the notification in [pdu], or returns null when it is another kind of
/// message, such as a delivery report. Throws a [FormatException] when it is
/// damaged.
MmsNotification? readMmsNotification(Uint8List pdu) => _guard(() {
  final headers = _MmsHeaders.read(_Reader(pdu));
  if (headers.messageType != _notificationType) return null;
  final location = headers.text(_contentLocation);
  if (location == null || location.isEmpty) {
    throw const FormatException('MMS notification without an address');
  }
  final (after, at) = headers.expiry;
  return MmsNotification(
    contentLocation: location,
    transactionId: headers.text(_transactionId) ?? '',
    sender: headers.sender,
    expiresAfter: after,
    expiresAt: at,
  );
});

/// Reads the downloaded message in [pdu]. Throws a [FormatException] when it
/// is damaged, or is the server's answer that it could not give the message.
MmsContent readMms(Uint8List pdu) => _guard(() {
  final reader = _Reader(pdu);
  final headers = _MmsHeaders.read(reader);
  if (headers.messageType != _retrievedType) {
    throw FormatException('Not a downloaded MMS: ${headers.messageType}');
  }
  final status = headers.values[_retrieveStatus]?.number;
  if (status != null && status != 0) {
    throw FormatException('The server did not give the MMS: status $status');
  }
  final type = headers.contentType;
  if (type == null) throw const FormatException('MMS without content');
  final parts = <MmsPart>[];
  _readBody(type, const {}, reader.rest(), parts, depth: 0);
  return MmsContent(
    sender: headers.sender,
    subject: headers.values[_subject]?.encodedText ?? '',
    parts: parts,
  );
});

/// The answer that the message of [transactionId] was downloaded. Without it
/// the operator keeps sending the notification again.
Uint8List writeMmsReceived(String transactionId) => Uint8List.fromList([
  0x80 | _messageType, 0x80 | 0x03, // m-notifyresp-ind
  0x80 | _transactionId, ...utf8.encode(transactionId), 0,
  0x80 | 0x0D, 0x80 | 0x12, // MMS version 1.2
  0x80 | 0x15, 0x80 | 0x01, // status: retrieved
]);

// Field numbers, without the high bit they are sent with.
const _contentLocation = 0x03;
const _contentTypeField = 0x04;
const _expiry = 0x08;
const _from = 0x09;
const _messageType = 0x0C;
const _subject = 0x16;
const _transactionId = 0x18;
const _retrieveStatus = 0x19;

const _notificationType = 0x02;
const _retrievedType = 0x04;

/// Damaged input must never escape as another error than [FormatException].
T _guard<T>(T Function() read) {
  try {
    return read();
  } on RangeError catch (e) {
    throw FormatException('Damaged MMS: $e');
  }
}

/// The fields before the content.
class _MmsHeaders {
  _MmsHeaders(this.values, this.contentType);

  factory _MmsHeaders.read(_Reader reader) {
    final values = <int, _Value>{};
    while (!reader.atEnd) {
      if (reader.peek < 0x80) {
        // An operator's own field: a name and a value, both text.
        reader
          ..value()
          ..value();
        continue;
      }
      final field = reader.byte() & 0x7F;
      final value = reader.value();
      // The content type is the last field; the content follows it.
      if (field == _contentTypeField) {
        return _MmsHeaders(values, _ContentType.of(value));
      }
      values.putIfAbsent(field, () => value);
    }
    return _MmsHeaders(values, null);
  }

  final Map<int, _Value> values;
  final _ContentType? contentType;

  int? get messageType => values[_messageType]?.number;

  String? text(int field) => values[field]?.plainText;

  /// The sender's number, email address or name.
  String? get sender {
    final block = values[_from]?.block;
    // 0x80: an address follows. Otherwise the sender hides it.
    if (block == null || block.isEmpty || block.first != 0x80) return null;
    final address = _Reader(
      Uint8List.sublistView(block, 1),
    ).value().encodedText.split(_addressType).first.trim();
    return address.isEmpty ? null : address;
  }

  static final _addressType = RegExp('/TYPE=', caseSensitive: false);

  (Duration?, DateTime?) get expiry {
    final block = values[_expiry]?.block;
    if (block == null || block.length < 2) return (null, null);
    final seconds = _Reader(Uint8List.sublistView(block, 1)).value().number;
    if (seconds == null || seconds < 0 || seconds > 0xFFFFFFFF) {
      return (null, null);
    }
    return block.first == 0x80
        ? (null, DateTime.fromMillisecondsSinceEpoch(seconds * 1000))
        : (Duration(seconds: seconds), null);
  }
}

/// A content type with the parameters that matter here.
class _ContentType {
  const _ContentType(this.type, {this.charset, this.name});

  factory _ContentType.of(_Value value) {
    final block = value.block;
    if (block == null) return _ContentType(_typeName(value));
    final reader = _Reader(block);
    final type = _typeName(reader.value());
    int? charset;
    String? name;
    while (!reader.atEnd) {
      final key = reader.value();
      if (reader.atEnd) break;
      final parameter = reader.value();
      switch (key.number ?? key.plainText?.toLowerCase()) {
        case 0x01 || 'charset':
          charset =
              parameter.number ??
              _charsetNumbers[parameter.plainText?.toLowerCase()];
        case 0x05 || 0x17 || 'name':
          name = parameter.plainText;
      }
    }
    return _ContentType(type, charset: charset, name: name);
  }

  final String type;
  final int? charset;
  final String? name;

  static String _typeName(_Value value) =>
      (value.number == null ? value.plainText : _knownTypes[value.number])
          ?.trim()
          .toLowerCase() ??
      'application/octet-stream';
}

/// Adds the parts of [body] to [parts]; a multipart inside is taken apart.
void _readBody(
  _ContentType type,
  Map<Object, String> headers,
  Uint8List body,
  List<MmsPart> parts, {
  required int depth,
}) {
  final isMultipart =
      type.type.startsWith('multipart/') ||
      type.type.startsWith('application/vnd.wap.multipart.');
  if (!isMultipart) {
    final encoding = headers['content-transfer-encoding']?.toLowerCase();
    parts.add(
      MmsPart(
        type: type.type,
        data: encoding == 'base64' ? _fromBase64(body) : body,
        charset: type.charset,
        name: type.name,
        contentId: headers[_partContentId],
        contentLocation: headers[_partContentLocation],
      ),
    );
    return;
  }
  if (depth > 4) throw const FormatException('MMS nested too deep');
  final reader = _Reader(body);
  final count = reader.uintvar();
  for (var i = 0; i < count && !reader.atEnd; i++) {
    final headersLength = reader.uintvar();
    final dataLength = reader.uintvar();
    final partReader = _Reader(reader.take(headersLength));
    final data = reader.take(dataLength);
    final partType = _ContentType.of(partReader.value());
    final partHeaders = <Object, String>{};
    while (!partReader.atEnd) {
      final key = partReader.value();
      if (partReader.atEnd) break;
      final text = partReader.value().plainText;
      final name = key.number ?? key.plainText?.toLowerCase();
      if (name != null && text != null) partHeaders[name] = text;
    }
    _readBody(partType, partHeaders, data, parts, depth: depth + 1);
  }
}

const _partContentId = 0x40;
const _partContentLocation = 0x0E;

Uint8List _fromBase64(Uint8List data) => base64.decode(
  latin1.decode(data).replaceAll(RegExp(r'[^A-Za-z0-9+/=]'), ''),
);

/// One encoded value. The first byte says which of three forms it has.
class _Value {
  const _Value({this.short, this.block, this.string});

  /// A number below 128 in one byte.
  final int? short;

  /// Bytes with their length before them.
  final Uint8List? block;

  /// Bytes up to a zero.
  final Uint8List? string;

  /// The value as a number, or null when it is text.
  int? get number {
    if (short != null) return short;
    final bytes = block;
    if (bytes == null || bytes.isEmpty || bytes.length > 7) return null;
    return bytes.fold<int>(0, (sum, byte) => (sum << 8) | byte);
  }

  /// The value as text without a character set, or null for a number.
  String? get plainText => string == null ? null : _decodeText(string!, null);

  /// The value as text, which may name its character set first.
  String get encodedText {
    final bytes = block;
    if (bytes == null) return plainText ?? '';
    final reader = _Reader(bytes);
    if (reader.atEnd) return '';
    final charset = reader.value().number;
    var text = reader.rest();
    // A quote protects a first letter that would look like a length.
    if (text.isNotEmpty && text.first == 0x7F) {
      text = Uint8List.sublistView(text, 1);
    }
    return _decodeText(text, charset);
  }
}

class _Reader {
  _Reader(this._bytes);

  final Uint8List _bytes;
  int _at = 0;

  bool get atEnd => _at >= _bytes.length;

  int get peek => _bytes[_at];

  int byte() => _bytes[_at++];

  Uint8List take(int length) {
    final result = Uint8List.sublistView(_bytes, _at, _at + length);
    _at += length;
    return result;
  }

  Uint8List rest() => take(_bytes.length - _at);

  /// A number in groups of 7 bits; the high bit says that more follow.
  int uintvar() {
    var result = 0;
    for (var i = 0; i < 5; i++) {
      final next = byte();
      result = (result << 7) | (next & 0x7F);
      if (next < 0x80) return result;
    }
    throw const FormatException('Damaged MMS: a length does not end');
  }

  _Value value() {
    final first = peek;
    if (first >= 0x80) return _Value(short: byte() & 0x7F);
    if (first < 0x20) {
      _at++;
      return _Value(block: take(first == 0x1F ? uintvar() : first));
    }
    // 0x7F and '"' only introduce the text.
    if (first == 0x7F || first == 0x22) _at++;
    final end = _bytes.indexOf(0, _at);
    if (end < 0) throw const FormatException('Damaged MMS: a text has no end');
    final string = Uint8List.sublistView(_bytes, _at, end);
    _at = end + 1;
    return _Value(string: string);
  }
}

/// Decodes [bytes]. A character set this app does not know is read as UTF-8,
/// which phones use; a wrong letter is better than a lost message.
String _decodeText(Uint8List bytes, int? charset) {
  final String text;
  switch (charset) {
    case 4:
      text = latin1.decode(bytes);
    case 1000 || 1013 || 1014 || 1015:
      text = _decodeUtf16(bytes, littleEndian: charset == 1014);
    default:
      text = utf8.decode(bytes, allowMalformed: true);
  }
  return text.replaceAll('\u0000', '');
}

String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
  var little = littleEndian;
  var start = 0;
  if (bytes.length >= 2) {
    final mark = (bytes[0] << 8) | bytes[1];
    if (mark == 0xFEFF || mark == 0xFFFE) {
      little = mark == 0xFFFE;
      start = 2;
    }
  }
  return String.fromCharCodes([
    for (var i = start; i + 1 < bytes.length; i += 2)
      little ? bytes[i] | (bytes[i + 1] << 8) : (bytes[i] << 8) | bytes[i + 1],
  ]);
}

const _charsetNumbers = {
  'utf-8': 106,
  'us-ascii': 3,
  'iso-8859-1': 4,
  'iso-10646-ucs-2': 1000,
  'utf-16be': 1013,
  'utf-16le': 1014,
  'utf-16': 1015,
};

/// The content types with a number that an MMS uses.
const _knownTypes = {
  0x02: 'text/html',
  0x03: 'text/plain',
  0x06: 'text/x-vcalendar',
  0x07: 'text/x-vcard',
  0x0B: 'multipart/*',
  0x0C: 'multipart/mixed',
  0x0F: 'multipart/alternative',
  0x1D: 'image/gif',
  0x1E: 'image/jpeg',
  0x1F: 'image/tiff',
  0x20: 'image/png',
  0x21: 'image/vnd.wap.wbmp',
  0x22: 'application/vnd.wap.multipart.*',
  0x23: 'application/vnd.wap.multipart.mixed',
  0x26: 'application/vnd.wap.multipart.alternative',
  0x33: 'application/vnd.wap.multipart.related',
};
