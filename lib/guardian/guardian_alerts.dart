import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../filter/rules_sms_filter.dart';
import '../sms/confirmed_send.dart';
import '../sms/message_repository.dart';
import '../ui/strings.dart';
import 'guardian.dart';

/// Tells the guardian by SMS that a scam was blocked: when, and what kind
/// (#231). It never gets the message, its sender or its link, so none of them
/// can end up in the alert.
///
/// At most one alert is sent an hour. Scams that are blocked meanwhile are
/// counted in the next alert, which goes out with the next scam after that. So
/// are the scams of an alert that did not go out, and then the hour does not
/// count.
class GuardianAlerts {
  /// Creates the alerts for the guardian in [store]. [file] remembers the last
  /// alert. The SMS goes out through [messages]. [now] is the clock, for tests.
  GuardianAlerts({
    required this.store,
    required this.file,
    required this.messages,
    this.now = DateTime.now,
  });

  /// File name inside the app's files folder.
  static const fileName = 'guardian_alerts.json';

  /// The least time between two alerts.
  static const pause = Duration(hours: 1);

  /// Keeps the guardian.
  final GuardianStore store;

  /// Remembers when the last alert was sent and how many scams wait.
  final File file;

  /// Sends the SMS.
  final MessageRepository messages;

  /// The current time.
  final DateTime Function() now;

  /// One change after the other, so that two scams at once do not send two
  /// alerts.
  Future<void> _last = Future<void>.value();

  Future<void> _answered = Future<void>.value();

  /// Done when Android's answer about the last alert is saved.
  @visibleForTesting
  Future<void> get answered => _answered;

  /// A confirmed scam of this [kind], received at [at], was blocked. Does
  /// nothing without a guardian. Throws when the phone does not take the alert.
  ///
  /// Does not wait for Android to say whether it went out, because the message
  /// that was blocked must not wait for that.
  Future<void> scamBlocked(ScamKind kind, DateTime at) =>
      _inTurn(() => _scamBlocked(kind, at));

  Future<void> _inTurn(Future<void> Function() change) {
    final turn = _last.then((_) => change());
    _last = turn.then((_) {}, onError: (Object _) {});
    return turn;
  }

  Future<void> _scamBlocked(ScamKind kind, DateTime at) async {
    final guardian = await store.read();
    if (guardian == null) return;
    final time = now();
    final before = await _read(guardian.number);
    final lastSent = before.lastSent;
    if (lastSent != null) {
      final passed = time.difference(lastSent);
      // A time in the future means that the clock was changed.
      if (!passed.isNegative && passed < pause) {
        await _write(before.withOneMore);
        return;
      }
    }
    // First, so that the app stopping right now cannot lead to two alerts.
    // Until the alert went out, its scams still count for the next one.
    final sending = _State(guardian.number, time, before.waiting + 1);
    await _write(sending);
    final SmsOnItsWay sms;
    try {
      sms = await sendSms(
        messages,
        guardian.number,
        Strings.forLanguage(
          await store.language(),
        ).guardianAlert(kind, at, more: before.waiting),
      );
    } on Object {
      await _write(before.withOneMore);
      rethrow;
    }
    _answered = sms.wentOut
        .then((sent) => _inTurn(() => _answer(sending, lastSent, sent: sent)))
        .onError((e, _) {
          debugPrint('SafeSMS: saving the last alert failed: ${e.runtimeType}');
        });
  }

  /// Android said whether the alert of [sending] went out. More scams may have
  /// come since. [before] is when the alert before it was sent.
  Future<void> _answer(
    _State sending,
    DateTime? before, {
    required bool sent,
  }) async {
    final state = await _read(sending.number);
    if (state.lastSent?.millisecondsSinceEpoch !=
        sending.lastSent?.millisecondsSinceEpoch) {
      return; // There is another guardian by now.
    }
    final waiting = state.waiting - (sent ? sending.waiting : 0);
    await _write(
      _State(state.number, sent ? state.lastSent : before, waiting),
    );
  }

  /// What is known about the alerts to [number]. Another guardian starts
  /// afresh, and so does a damaged file.
  Future<_State> _read(String number) async {
    try {
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map<String, Object?> && json['number'] == number) {
          final sent = json['lastSent'];
          final waiting = json['waiting'];
          return _State(
            number,
            sent is int ? DateTime.fromMillisecondsSinceEpoch(sent) : null,
            waiting is int ? waiting : 0,
          );
        }
      }
    } on Exception catch (e) {
      debugPrint('SafeSMS: reading the last alert failed: ${e.runtimeType}');
    }
    return _State(number, null, 0);
  }

  Future<void> _write(_State state) async {
    await file.parent.create(recursive: true);
    final draft = File('${file.path}.tmp');
    await draft.writeAsString(
      jsonEncode({
        'number': state.number,
        'lastSent': state.lastSent?.millisecondsSinceEpoch,
        'waiting': state.waiting,
      }),
      flush: true,
    );
    await draft.rename(file.path);
  }
}

class _State {
  const _State(this.number, this.lastSent, this.waiting);

  final String number;
  final DateTime? lastSent;

  /// Scams blocked since [lastSent] that no alert mentioned yet.
  final int waiting;

  _State get withOneMore => _State(number, lastSent, waiting + 1);
}
