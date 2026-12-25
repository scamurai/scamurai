import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'message_repository.dart';

/// [MessageRepository] on the phone's own SMS store, through the
/// `safesms/sms` channel (`android/.../sms/SmsChannel.kt`).
///
/// Reading needs READ_SMS and writing needs the default SMS role, so until
/// the setup screen has run, reads return an empty list instead of throwing.
class AndroidMessageRepository implements MessageRepository {
  /// Creates the repository. [channel] is for tests.
  AndroidMessageRepository({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_onNativeCall);
  }

  /// Name of the platform channel; must match `SmsChannel.NAME` in Kotlin.
  static const channelName = 'safesms/sms';

  final MethodChannel _channel;
  final _controller = StreamController<Message>.broadcast();

  @override
  Future<List<Message>> conversations() => _list('conversations');

  @override
  Future<List<Message>> messages(
    String address, {
    DateTime? before,
    int limit = messagePageSize,
  }) => _list('messages', {
    'address': address,
    'before': before?.millisecondsSinceEpoch,
    'limit': limit,
  });

  @override
  Future<List<Message>> search(
    String text, {
    String? address,
    int limit = messagePageSize,
  }) => _list('search', {'text': text, 'address': address, 'limit': limit});

  @override
  Future<void> send(String address, String body) async {
    final stored = await _call('send', {'address': address, 'body': body});
    if (stored != null) _controller.add(messageFromMap(stored));
  }

  @override
  Future<void> resend(Message message) async {
    final stored = await _call('resend', {'id': message.id});
    if (stored != null) _controller.add(messageFromMap(stored));
  }

  @override
  Future<void> saveIncoming(Message message) async {
    final mms = message.mms;
    final stored =
        await _call(mms == null ? 'insertIncoming' : 'insertIncomingMms', {
          'address': message.address,
          'timestamp': message.timestamp.millisecondsSinceEpoch,
          if (mms == null) 'body': message.body else ..._mmsToMap(mms),
        });
    _controller.add(stored == null ? message : messageFromMap(stored));
  }

  /// Whether the MMS with this [IncomingMms.id] is already stored.
  Future<bool> hasMms(String id) async =>
      await _channel.invokeMethod<bool>('hasMms', {'id': id}) ?? false;

  @override
  Future<Uint8List?> picture(String id) =>
      _channel.invokeMethod<Uint8List>('picture', {'id': id});

  /// Like [messages], but throws a [PlatformException] when the store cannot
  /// be read, so that it is not mistaken for "no such message".
  Future<List<Message>> readMessages(String address, {DateTime? before}) =>
      _read('messages', {
        'address': address,
        'before': before?.millisecondsSinceEpoch,
        'limit': messagePageSize,
      });

  /// Every received SMS in the phone's SMS store, newest first. For the
  /// setup cleanup (`existing_sms_cleanup.dart`). Throws when they cannot be
  /// read, so that the cleanup does not count them as checked.
  Future<List<Message>> inbox() => _read('inbox');

  /// Removes the stored message with [id] from the phone's SMS store. Throws
  /// when it is still there: Android can refuse without an error.
  Future<void> delete(String id) async {
    if (await _channel.invokeMethod<bool>('delete', {'id': id}) != true) {
      throw StateError('The message is still in the SMS store');
    }
  }

  @override
  Stream<Message> get newMessages => _controller.stream;

  @override
  Future<String?> contactName(String address) async {
    try {
      return await _channel.invokeMethod<String>('contactName', {
        'address': address,
      });
    } on PlatformException {
      return null; // No contacts permission: show the number.
    }
  }

  /// Like [contactName], but throws a [PlatformException] when the contacts
  /// cannot be read, so that it is not mistaken for "not a contact".
  Future<String?> lookupContact(String address) =>
      _channel.invokeMethod<String>('lookupContact', {'address': address});

  Future<Map<Object?, Object?>?> _call(String method, Object? args) =>
      _channel.invokeMapMethod<Object?, Object?>(method, args);

  Future<List<Message>> _list(String method, [Object? args]) async {
    try {
      return await _read(method, args);
    } on PlatformException catch (e) {
      // Usually a missing permission before setup; show an empty inbox.
      debugPrint('SafeSMS: $method failed: ${e.code} ${e.message}');
      return [];
    }
  }

  Future<List<Message>> _read(String method, [Object? args]) async {
    final rows = await _channel.invokeListMethod<Object?>(method, args);
    if (rows == null) {
      throw PlatformException(code: 'no-answer', message: 'No list came back');
    }
    return [
      for (final row in rows) messageFromMap(row! as Map<Object?, Object?>),
    ];
  }

  /// Native code calls `onMessageStored` when a message was stored outside
  /// this engine (for example by the background receiver), and
  /// `onMessageChanged` when a stored message changed (a send failed).
  Future<Object?> _onNativeCall(MethodCall call) async {
    if (call.method == 'onMessageStored' || call.method == 'onMessageChanged') {
      _controller.add(messageFromMap(call.arguments as Map<Object?, Object?>));
    }
    return null;
  }
}

/// Builds a [Message] from the map the Kotlin side sends.
Message messageFromMap(Map<Object?, Object?> map) => Message(
  id: map['id']! as String,
  address: map['address']! as String,
  body: map['body'] as String? ?? '',
  timestamp: DateTime.fromMillisecondsSinceEpoch(
    (map['timestamp']! as num).toInt(),
  ),
  isIncoming: map['isIncoming']! as bool,
  contactName: map['contactName'] as String?,
  failed: map['failed'] as bool? ?? false,
  pictures: (map['pictures'] as List<Object?>? ?? const []).cast<String>(),
  hasOtherFile: map['hasOtherFile'] as bool? ?? false,
);

/// What `MmsStore.kt` needs to store [mms].
Map<String, Object?> _mmsToMap(IncomingMms mms) => {
  'id': mms.id,
  'subject': mms.content.subject,
  'parts': [
    for (final part in mms.content.parts)
      {
        'type': part.type,
        'name': part.name,
        'contentId': part.contentId,
        'contentLocation': part.contentLocation,
        // The phone's store keeps texts as text and everything else as files.
        if (part.isText || part.isLayout)
          'text': part.text
        else
          'data': part.data,
      },
  ],
};
