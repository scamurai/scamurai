import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'hidden_store.dart';
import 'incoming_sms_handler.dart';
import 'message_repository.dart';
import 'mms_pdu.dart';

/// What receiving picture messages needs from the phone.
abstract interface class MmsPhone {
  /// Starts downloading the message at [url] over the SIM [subscription] into
  /// `<name>.part`. When all of it is there, the file becomes `<name>.pdu` and
  /// [MmsReceiver.process] is called again.
  Future<void> download(String name, String url, int subscription);

  /// Sends the operator the answer [pdu] about the message at [url].
  Future<void> acknowledge(
    String name,
    String url,
    int subscription,
    Uint8List pdu,
  );

  /// Whether the operator of [subscription] leaves the transaction id out of
  /// the addresses in its notifications.
  Future<bool> appendsTransactionId(int subscription);

  /// Whether the message with this [IncomingMms.id] is in the phone's store.
  Future<bool> isSaved(String id);
}

/// Receives picture messages (MMS).
///
/// The operator sends only a notification with an address; the message is then
/// downloaded from there. Each message is a few files in [folder], named after
/// when the notification came and which SIM it came to:
///
/// - `.ind`: the notification, written by `MmsDeliverReceiver.kt`. It is there
///   until the message was stored or hidden, so a message is not lost when
///   there is no mobile data or the phone goes off half-way.
/// - `.part`: a download that is still running.
/// - `.pdu`: the downloaded message.
///
/// The text goes through the same [handler] as every SMS. Nothing is shown
/// before that.
class MmsReceiver {
  /// Creates the receiver.
  MmsReceiver({
    required this.folder,
    required this.handler,
    required this.hiddenStore,
    required this.phone,
    this.now = DateTime.now,
  });

  /// Name of [folder] in the app's files; must match `MmsFiles.kt`.
  static const folderName = 'mms';

  /// Sender shown when the operator does not say who sent the message.
  static const hiddenSender = 'MMS';

  /// Where the messages on their way are.
  final Directory folder;

  /// The handler with the newest lists. It decides, then stores and notifies,
  /// or hides.
  final IncomingSmsHandler Function() handler;

  /// Where [handler] hides messages.
  final HiddenStore hiddenStore;

  /// Downloads, answers and looks up.
  final MmsPhone phone;

  /// The clock, for tests.
  final DateTime Function() now;

  Future<void> _last = Future.value();

  /// Continues with every message on its way: starts its download, or decides
  /// about a downloaded one. Returns how many are still not here, so the phone
  /// tries again later. Calls wait for each other.
  Future<int> process() {
    final result = _last.then((_) => _process());
    _last = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<int> _process() async {
    if (!await folder.exists()) return 0;
    final files = await folder.list().where((entry) => entry is File).toList();
    final names = [
      for (final file in files)
        if (_notificationFile.firstMatch(file.uri.pathSegments.last)
            case final match?)
          match[1]!,
    ]..sort();
    var waiting = 0;
    final seen = <(int, String)>{};
    for (final name in names) {
      try {
        if (await _continue(name, seen)) waiting++;
      } on Object catch (e) {
        // Its files are still there, so it is tried again.
        _log('a picture message failed: $e');
        waiting++;
      }
    }
    await _deleteLeftovers(files.cast<File>(), names.toSet());
    return waiting;
  }

  /// Returns true while the message is not here yet.
  Future<bool> _continue(String name, Set<(int, String)> seen) async {
    final [receivedMs, subscription] = [
      for (final part in name.split('_')) int.parse(part),
    ];
    final received = DateTime.fromMillisecondsSinceEpoch(receivedMs);
    // It could never be stored or hidden. It is not encrypted here, so it
    // stays no longer than a hidden message. This comes before everything
    // that can fail, or it would stay for as long as that fails.
    if (now().difference(received) > HiddenStore.retention) {
      _log('an undecided MMS was dropped after 30 days');
      await _finish(name);
      return false;
    }
    final MmsNotification? notification;
    try {
      notification = readMmsNotification(
        await _file(name, 'ind').readAsBytes(),
      );
    } on FormatException catch (e) {
      _log('an unreadable MMS notification was dropped: ${e.message}');
      await _finish(name);
      return false;
    }
    // Such as a report that a sent message arrived.
    if (notification == null) {
      await _finish(name);
      return false;
    }
    var url = notification.contentLocation;
    // Some operators send the address without its last part.
    if (url.endsWith('=') && await phone.appendsTransactionId(subscription)) {
      url += notification.transactionId;
    }
    // The same notification twice. On the other SIM the same address can be
    // another message.
    if (!seen.add((subscription, url))) {
      await _finish(name);
      return false;
    }
    final id = sha256.convert(utf8.encode('$subscription $url')).toString();

    final pdu = _file(name, 'pdu');
    // Stored before the app stopped, or released from the spam folder: it is
    // not judged or notified again.
    final isSaved = await phone.isSaved(id);
    if (!isSaved && await pdu.exists()) {
      final bytes = await pdu.readAsBytes();
      final MmsContent content;
      try {
        content = readMms(bytes);
      } on FormatException catch (e) {
        _log('a downloaded MMS is unreadable: ${e.message}');
        await pdu.delete();
        return !_isExpired(notification, received);
      }
      await _decide(
        IncomingMms(id: id, content: content, pdu: bytes),
        sender: _withPlus(
          content.sender ?? notification.sender ?? hiddenSender,
        ),
        received: received,
      );
    } else if (!isSaved && !await _isHere(id)) {
      if (_isExpired(notification, received)) {
        _log('an MMS was never downloaded; the operator deleted it');
        await _finish(name);
        return false;
      }
      final running = _file(name, 'part');
      if (!await running.exists() ||
          now().difference(await running.lastModified()) > _downloadLimit) {
        await phone.download(name, url, subscription);
      }
      return true;
    }
    // Also when it was already here: the operator repeats the notification
    // until it gets this answer.
    try {
      await phone.acknowledge(
        name,
        url,
        subscription,
        writeMmsReceived(notification.transactionId),
      );
    } on Object catch (e) {
      _log('answering the operator failed: $e');
    }
    await _finish(name);
    return false;
  }

  /// Lets [handler] store or hide [mms], unless that was done before the app
  /// stopped.
  Future<void> _decide(
    IncomingMms mms, {
    required String sender,
    required DateTime received,
  }) async {
    if (await _isHere(mms.id)) return;
    // The phone's MMS store keeps whole seconds, and a released message has to
    // get exactly the time it was hidden with.
    final seconds = received.millisecondsSinceEpoch ~/ 1000;
    final verdict = await handler().handle(
      sender: sender,
      body: mms.content.text,
      timestamp: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      mms: mms,
    );
    _log('MMS decided: verdict=${verdict.name}');
    if (!await _isHere(mms.id)) {
      throw StateError('it is neither stored nor hidden');
    }
  }

  /// Whether the message is hidden or stored. In this order: a release at the
  /// same moment stores it before it takes it out of the hidden store, so the
  /// other way round it could be missed in both.
  Future<bool> _isHere(String id) async =>
      (await hiddenStore.all()).any((sms) => sms.mms == id) ||
      await phone.isSaved(id);

  bool _isExpired(MmsNotification notification, DateTime received) {
    final end =
        notification.expiresAt ??
        received.add(notification.expiresAfter ?? _defaultExpiry);
    return now().isAfter(end);
  }

  File _file(String name, String extension) =>
      File('${folder.path}/$name.$extension');

  /// Deletes what is left of a message; the notification last, because the
  /// message counts as on its way as long as that is there.
  Future<void> _finish(String name) async {
    for (final extension in const ['part', 'pdu', 'ind']) {
      final file = _file(name, extension);
      if (await file.exists()) await file.delete();
    }
  }

  /// Deletes old files that belong to no message, such as sent answers.
  Future<void> _deleteLeftovers(List<File> files, Set<String> names) async {
    for (final file in files) {
      final name = file.uri.pathSegments.last.split('.').first;
      if (names.contains(name) || !await file.exists()) continue;
      if (now().difference(await file.lastModified()) > _downloadLimit) {
        await file.delete();
      }
    }
  }

  /// Israeli operators can send 972541234567 for +972541234567. Without the
  /// plus Android matches it to no contact and no conversation.
  static String _withPlus(String sender) =>
      _israeliWithoutPlus.hasMatch(sender) ? '+$sender' : sender;

  static final _israeliWithoutPlus = RegExp(r'^972[1-9][0-9]{7,8}$');

  static final _notificationFile = RegExp(r'^(\d+_-?\d+)\.ind$');

  /// After this long, a download that did not end is started again.
  static const _downloadLimit = Duration(minutes: 5);

  /// Used when the operator does not say when it deletes the message.
  static const _defaultExpiry = Duration(days: 7);

  void _log(String text) => debugPrint('SafeSMS: $text');
}
