/// Reads and writes the binary messages (PDUs) of the MMS protocol.
///
/// Written from the public specifications: OMA MMS Encapsulation (the fields)
/// and WAP-230 WSP (how a value is encoded). Only what receiving needs: the
/// notification that a message waits, the message itself, and the answer that
/// it was downloaded. Pure Dart, so it is tested without a phone.
library;

import 'dart:convert';
import 'dart:math';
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
  const MmsContent({
    this.sender,
    this.subject = '',
    this.parts = const [],
    this.isReadable = true,
  });

  /// Who sent it, or null when the message does not say.
  final String? sender;

  /// The subject line, or empty.
  final String subject;

  /// Texts, pictures and other files, in order.
  final List<MmsPart> parts;

  /// False when a text has an encoding or character set this app does not
  /// know, so that nobody can say what is in it.
  final bool isReadable;

  /// Everything there is to read: the subject and the texts, one under the
  /// other. The conversation shows this; the filter checks [checkedText].
  /// `MmsStore.kt` builds the same text from the phone's message store.
  String get text => [
    subject,
    for (final part in parts)
      if (part.isText) part.text,
  ].where((text) => text.isNotEmpty).join('\n');

  /// What the filter checks: [text], and the text and links of parts that are
  /// not shown, such as HTML. Null when it cannot be checked, because it is
  /// not [isReadable] or longer than [maxCheckedLength]; it could hide a scam.
  String? get checkedText {
    if (!isReadable) return null;
    final hidden = [
      for (final part in parts)
        if (!part.isText && part.type.startsWith('text/') || part.isMarkup)
          part.text,
    ];
    final length = [text, ...hidden].fold(0, (sum, t) => sum + t.length);
    if (length > maxCheckedLength) return null;
    // Such a part defines its own names for texts, so a link can be anywhere.
    if (hidden.any((text) => _ownNames.hasMatch(text))) return null;
    return _splitLongWords(
      [
        text,
        for (final part in parts)
          if (part.isMarkup)
            _markupText(part.text, isPage: part.isPage)
          else if (!part.isText && part.type.startsWith('text/'))
            part.text,
      ].where((text) => text.isNotEmpty).join('\n'),
    );
  }

  /// Whether websites in [checkedText] may be looked up on the server: only
  /// when it is exactly the [text] of the message. In pieces of a long link,
  /// or in a part that is not shown, something private such as a file name
  /// can look like a website, and it must not leave the phone.
  bool get canLookUpLinks => checkedText == text;

  /// Longest text that is checked, in characters: ten full pages. The filter
  /// runs in the engine that receives every SMS, so it must not take long.
  static const maxCheckedLength = 20000;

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

  /// Whether this is a web page or similar, with text and links inside tags.
  bool get isMarkup =>
      !isLayout &&
      (type.endsWith('+xml') ||
          const {
            'text/html',
            'text/xml',
            'application/xml',
            'text/vnd.wap.wml',
            'text/vnd.wap.si',
            'text/vnd.wap.sl',
          }.contains(type));

  /// Whether this is a web page: the user of an app that shows it sees its
  /// words and links, and not everything that is in it.
  bool get isPage =>
      type == 'text/html' ||
      type == 'application/xhtml+xml' ||
      type == 'application/vnd.wap.xhtml+xml';

  /// Whether this only says how a slide show places the other parts.
  bool get isLayout =>
      type == 'application/smil' || type == 'application/smil+xml';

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
  final subject = headers.values[_subject];
  final areReadable = _readBody(type, const {}, reader.rest(), parts, depth: 0);
  return MmsContent(
    sender: headers.sender,
    subject: subject?.encodedText ?? '',
    parts: parts,
    isReadable: areReadable && _isReadableCharset(subject?.charset),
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
          charset = parameter.number ?? _charsetNumber(parameter.plainText);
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
/// Returns false when one of them is a text that cannot be read.
bool _readBody(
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
    final encoding = headers['content-transfer-encoding']?.trim().toLowerCase();
    final part = MmsPart(
      type: type.type,
      data: switch (encoding) {
        'base64' => _fromBase64(body),
        'quoted-printable' => _fromQuotedPrintable(body),
        _ => body,
      },
      charset: type.charset,
      name: type.name,
      contentId: headers[_partContentId],
      contentLocation: headers[_partContentLocation],
    );
    parts.add(part);
    return !(part.type.startsWith('text/') || part.isMarkup) ||
        _knownEncodings.contains(encoding) && _isReadableCharset(type.charset);
  }
  if (depth > 4) throw const FormatException('MMS nested too deep');
  final reader = _Reader(body);
  final count = reader.uintvar();
  var areReadable = true;
  // All of them must be there: a message that was cut off is downloaded again.
  for (var i = 0; i < count; i++) {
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
    if (!_readBody(partType, partHeaders, data, parts, depth: depth + 1)) {
      areReadable = false;
    }
  }
  return areReadable;
}

const _partContentId = 0x40;
const _partContentLocation = 0x0E;

Uint8List _fromBase64(Uint8List data) => base64.decode(
  base64.normalize(
    latin1.decode(data).replaceAll(RegExp('[^A-Za-z0-9+/=]'), ''),
  ),
);

/// `=2E` is a dot, and `=` at the end of a line joins it to the next.
Uint8List _fromQuotedPrintable(Uint8List data) => latin1.encode(
  latin1
      .decode(data)
      .replaceAll(RegExp(r'=[ \t]*\r?\n'), '')
      .replaceAllMapped(
        RegExp('=([0-9A-Fa-f]{2})'),
        (match) => String.fromCharCode(int.parse(match[1]!, radix: 16)),
      ),
);

const _knownEncodings = {
  null,
  '7bit',
  '8bit',
  'binary',
  'base64',
  'quoted-printable',
};

/// The words and links of a web page. Of other markup, where nobody knows what
/// an app would show, also everything inside the tags.
String _markupText(String markup, {required bool isPage}) {
  final source = markup.replaceAll(_pageNames, ' ');
  return [
    // The text in a CDATA section is meant as it is, but some apps read it as
    // a page of its own.
    for (final page in {
      source.replaceAllMapped(
        _literalText,
        (match) => match[1]!.replaceAll('&', '&amp;').replaceAll('<', '&lt;'),
      ),
      source.replaceAllMapped(_literalText, (match) => match[1]!),
    }) ...[
      // The characters come last, or `&lt;` would look like a tag.
      _withCharacters(page.replaceAll(_tag, '')),
      if (!isPage) _withCharacters(page),
      for (final match in _attribute.allMatches(page))
        if (_withCharacters(match[2] ?? match[3] ?? match[4]!).trim()
            case final value
            when _linkAttribute.hasMatch(match[1]!) || _address.hasMatch(value))
          value.startsWith('//') ? 'https:$value' : value,
    ],
  ].join('\n');
}

String _withCharacters(String text) =>
    text.replaceAllMapped(_htmlCharacter, (match) {
      final code = match[1] != null
          ? int.tryParse(match[1]!, radix: 16)
          : int.tryParse(match[2] ?? '');
      if (code != null) {
        return code > 0 && code <= 0x10FFFF ? String.fromCharCode(code) : ' ';
      }
      return _htmlCharacters[match[3]?.toLowerCase()] ?? match[0]!;
    });

/// Up to the end of the text when it is not closed.
final _literalText = RegExp(
  r'<!\[CDATA\[(.*?)(?:\]\]>|$)',
  caseSensitive: false,
  dotAll: true,
);
final _ownNames = RegExp('<!ENTITY', caseSensitive: false);

/// An address in angle brackets is not a tag.
final _tag = RegExp('<(?!https?:)[/!?a-z][^<>]*>', caseSensitive: false);

/// Addresses that only name the kind of page; they are not links.
final _pageNames = RegExp(
  r'''<!doctype[^<>]*>|xmlns(?::\w+)?\s*=\s*(?:"[^"]*"|'[^']*')''',
  caseSensitive: false,
);
final _attribute = RegExp(
  r'''\b([a-z]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'<>]+))''',
  caseSensitive: false,
);
final _linkAttribute = RegExp(r'^(?:href|action)$', caseSensitive: false);
final _address = RegExp(r'^(?:https?:|//|www\.)', caseSensitive: false);
final _htmlCharacter = RegExp(
  '&(?:#x([0-9a-f]{1,6})|#([0-9]{1,7})|([a-z]{2,6}));?',
  caseSensitive: false,
);
const _htmlCharacters = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'period': '.',
  'colon': ':',
  'sol': '/',
  'shy': '',
};

/// Cuts every word above [_longWord] characters into pieces. The time the
/// filter needs grows with the square of the longest word. The pieces overlap
/// by more than the longest website name, so a name is always whole in one.
String _splitLongWords(String text) =>
    text.replaceAllMapped(_longWords, (match) {
      final word = match[0]!;
      return [
        for (var at = 0; at == 0 || at + _overlap < word.length; at += _step)
          word.substring(at, min(at + _longWord, word.length)),
      ].join(' ');
    });

const _longWord = 1000;
const _overlap = 300;
const _step = _longWord - _overlap;
final _longWords = RegExp('\\S{${_longWord + 1},}');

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

  /// The character set the text of [encodedText] names, or null.
  int? get charset =>
      block == null || block!.isEmpty ? null : _Reader(block!).value().number;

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

/// The number of the character set called [name]; [_unknownCharset] when this
/// app cannot read it.
int? _charsetNumber(String? name) {
  if (name == null) return null;
  final known = name.trim().toLowerCase();
  return _charsetNumbers[known] ??
      (_likeAscii.hasMatch(known) ? null : _unknownCharset);
}

const _unknownCharset = -1;
final _likeAscii = RegExp(r'^(?:iso-8859-\d+(?:-[ei])?|windows-125\d)$');

/// Whether the links in a text of this character set can be found. Sets that
/// write English letters like ASCII are fine, also when this app gets their
/// other letters wrong.
bool _isReadableCharset(int? charset) => switch (charset) {
  null || 0 || 106 => true,
  1000 || 1013 || 1014 || 1015 => true,
  >= 3 && <= 13 || >= 81 && <= 85 || >= 109 && <= 112 => true,
  >= 2250 && <= 2259 => true,
  _ => false,
};

const _charsetNumbers = {
  'utf-8': 106,
  'us-ascii': 3,
  'iso-8859-1': 4,
  'iso-10646-ucs-2': 1000,
  'utf-16be': 1013,
  'utf-16le': 1014,
  'utf-16': 1015,
};

/// The content types with a number that an MMS uses, or that can hold text.
/// The numbers are those of Android's `PduContentTypes`.
const _knownTypes = {
  0x01: 'text/*',
  0x02: 'text/html',
  0x03: 'text/plain',
  0x04: 'text/x-hdml',
  0x05: 'text/x-ttml',
  0x06: 'text/x-vcalendar',
  0x07: 'text/x-vcard',
  0x08: 'text/vnd.wap.wml',
  0x09: 'text/vnd.wap.wmlscript',
  0x0A: 'text/vnd.wap.wta-event',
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
  0x27: 'application/xml',
  0x28: 'text/xml',
  0x2D: 'text/vnd.wap.si',
  0x2F: 'text/vnd.wap.sl',
  0x31: 'text/vnd.wap.co',
  0x33: 'application/vnd.wap.multipart.related',
  0x35: 'text/vnd.wap.connectivity-xml',
  0x3B: 'application/xhtml+xml',
  0x3C: 'application/wml+xml',
  0x3D: 'text/css',
  0x45: 'application/vnd.wap.xhtml+xml',
};
