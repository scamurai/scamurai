import 'dart:async';

import 'package:flutter/services.dart';

/// Which conversation a tapped "new message" notification asks to open.
///
/// The inbox listens to it and opens that conversation, so a tap lands on
/// the message instead of on the app's first screen.
abstract interface class NotificationTaps {
  /// The conversation of the notification that started the app, or that was
  /// tapped before anything listened to [taps]; null when there is none.
  /// Answers once; later calls return null. Listen to [taps] first, so that
  /// no tap is lost in between.
  Future<String?> takeLaunchConversation();

  /// Conversations of notifications tapped while the app is open.
  Stream<String> get taps;

  /// Removes the notification of the conversation with [address] (the
  /// senior is looking at it).
  Future<void> clear(String address);
}

/// [NotificationTaps] through the `safesms/open` channel in `MainActivity.kt`.
class AndroidNotificationTaps implements NotificationTaps {
  /// Creates it. [channel] is for tests.
  AndroidNotificationTaps({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('safesms/open') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openConversation' && call.arguments is String) {
        final address = call.arguments as String;
        // When Android had closed the app, the tap arrives while the app is
        // still starting, before the inbox is there to open it.
        if (_taps.hasListener) {
          _taps.add(address);
        } else {
          _waiting = address;
        }
      }
      return null;
    });
  }

  final MethodChannel _channel;
  final _taps = StreamController<String>.broadcast();

  /// The last conversation tapped while nothing listened to [taps].
  String? _waiting;

  @override
  Future<String?> takeLaunchConversation() async {
    final waiting = _waiting;
    _waiting = null;
    try {
      // Always asked, so that the older launch is not opened later.
      final launch = await _channel.invokeMethod<String>(
        'takeLaunchConversation',
      );
      return waiting ?? launch;
    } on PlatformException {
      return waiting;
    }
  }

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<void> clear(String address) async {
    try {
      await _channel.invokeMethod<void>('clearNotification', {
        'address': address,
      });
    } on PlatformException {
      // Nothing to clear.
    }
  }
}

/// In-memory [NotificationTaps] for tests and for running off a phone.
class FakeNotificationTaps implements NotificationTaps {
  /// Creates it; [launch] is what [takeLaunchConversation] answers first.
  FakeNotificationTaps({this.launch});

  /// The conversation the app was "started" for.
  String? launch;

  final _taps = StreamController<String>.broadcast();

  /// Addresses whose notification was cleared, in order.
  final cleared = <String>[];

  /// Simulates tapping a notification for [address].
  void tap(String address) => _taps.add(address);

  @override
  Future<String?> takeLaunchConversation() async {
    final address = launch;
    launch = null;
    return address;
  }

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<void> clear(String address) async => cleared.add(address);
}
