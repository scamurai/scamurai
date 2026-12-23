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

/// Where the spam folder reads the hidden messages from, and releases them.
abstract interface class HiddenMessages {
  /// Every hidden message, oldest first. Throws when they cannot be read.
  Future<List<BlockedSms>> all();

  /// Moves [sms] back to the inbox, at the time it was received. Throws when
  /// that fails; the message is then still hidden, and trying again is safe.
  Future<void> release(BlockedSms sms);
}

const _portName = 'safesms/hidden_messages';

/// Lets the screens read [store] and [release] its messages through
/// [BackgroundHiddenMessages].
///
/// Only the background engine has the channel that decrypts the store, and
/// the screens run in another engine of the same process. Both see the same
/// [IsolateNameServer], so the messages never leave the app's memory.
///
/// A request is a list with the port for the answer and the message to
/// release, or null to read them all. The answer is null when it failed. Two
/// engines can only send each other simple values, lists and maps.
void serveHiddenMessages(
  HiddenStore store, {
  required Future<void> Function(BlockedSms) release,
}) {
  final requests = ReceivePort();
  IsolateNameServer.removePortNameMapping(_portName);
  IsolateNameServer.registerPortWithName(requests.sendPort, _portName);
  unawaited(_answer(requests, store, release));
}

/// One request at a time, so releasing the same message again waits for the
/// first try and does not save it twice.
Future<void> _answer(
  ReceivePort requests,
  HiddenStore store,
  Future<void> Function(BlockedSms) release,
) async {
  await for (final request in requests) {
    final [reply as SendPort, toRelease as Map?] = request as List;
    try {
      if (toRelease == null) {
        reply.send([for (final sms in await store.all()) sms.toJson()]);
      } else {
        await release(BlockedSms.fromJson(toRelease.cast<String, Object?>()));
        reply.send(true);
      }
    } on Object catch (e) {
      debugPrint('SafeSMS: a request of the spam folder failed: $e');
      reply.send(null);
    }
  }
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
  Future<List<BlockedSms>> all() async => [
    for (final record in await _ask(null) as List)
      BlockedSms.fromJson((record as Map).cast<String, Object?>()),
  ];

  @override
  Future<void> release(BlockedSms sms) => _ask(sms.toJson());

  Future<Object> _ask(Map<String, Object?>? toRelease) async {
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
      port!.send([reply.sendPort, toRelease]);
      final Object? answer = await reply.first.timeout(timeout);
      return answer ?? (throw StateError('The background engine failed'));
    } finally {
      reply.close();
    }
  }
}
