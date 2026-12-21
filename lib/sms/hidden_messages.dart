import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'hidden_store.dart';
import 'incoming_sms_handler.dart';

/// The two groups of the spam folder.
enum HiddenGroup {
  /// The filter found nothing wrong, but strict mode does not know the
  /// sender. Opens without a PIN.
  unknownSenders,

  /// Suspicious, malicious, or never fully checked. Needs the PIN.
  blockedAsScam;

  /// The group of a message with the stored [verdict].
  ///
  /// Only messages the filter judged safe are open to everyone. All others,
  /// also `error`, `timeout` and verdicts this version does not know, may be
  /// scams and need the PIN.
  static HiddenGroup of(String verdict) => switch (verdict) {
    unknownSenderVerdict || saveFailedVerdict => unknownSenders,
    _ => blockedAsScam,
  };
}

/// Where the spam folder reads the hidden messages from.
abstract interface class HiddenMessages {
  /// Every hidden message, oldest first. Throws when they cannot be read.
  Future<List<BlockedSms>> all();
}

const _portName = 'safesms/hidden_messages';

/// Lets the screens read [store] through [BackgroundHiddenMessages].
///
/// Only the background engine has the channel that decrypts the store, and
/// the screens run in another engine of the same process. Both see the same
/// [IsolateNameServer], so the messages never leave the app's memory.
void serveHiddenMessages(HiddenStore store) {
  final requests = ReceivePort();
  IsolateNameServer.removePortNameMapping(_portName);
  IsolateNameServer.registerPortWithName(requests.sendPort, _portName);
  requests.listen((request) async {
    final reply = request as SendPort;
    try {
      reply.send([for (final sms in await store.all()) sms.toJson()]);
    } on Object catch (e) {
      debugPrint('SafeSMS: reading the hidden messages failed: $e');
      reply.send(null);
    }
  });
}

/// [HiddenMessages] read by the background engine; see [serveHiddenMessages].
class BackgroundHiddenMessages implements HiddenMessages {
  /// Creates the reader. It gives up after [timeout].
  const BackgroundHiddenMessages({this.timeout = const Duration(seconds: 10)});

  /// How long to wait for the background engine. It starts a moment after
  /// the app opens, so at first it may not be there yet.
  final Duration timeout;

  static const _retryDelay = Duration(milliseconds: 200);

  @override
  Future<List<BlockedSms>> all() async {
    final waited = Stopwatch()..start();
    SendPort? port;
    while ((port = IsolateNameServer.lookupPortByName(_portName)) == null) {
      if (waited.elapsed >= timeout) {
        throw TimeoutException('The background engine did not start', timeout);
      }
      await Future<void>.delayed(_retryDelay);
    }
    final reply = ReceivePort();
    try {
      port!.send(reply.sendPort);
      final records = await reply.first.timeout(timeout);
      if (records == null) throw StateError('The hidden store is unreadable');
      return [
        for (final record in records as List)
          BlockedSms.fromJson((record as Map).cast<String, Object?>()),
      ];
    } finally {
      reply.close();
    }
  }
}
