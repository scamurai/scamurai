import 'package:flutter/services.dart';

/// Becoming the phone's default SMS app, plus the other permissions SafeSMS
/// asks for. The setup screen talks only to this interface.
abstract interface class DefaultSmsRole {
  /// True when SafeSMS is the default SMS app.
  Future<bool> isHeld();

  /// Shows Android's "default SMS app" dialog. True if SafeSMS now holds it.
  Future<bool> request();

  /// Asks for contacts and (Android 13+) notifications. True if all granted.
  Future<bool> requestPermissions();

  /// Whether the app may read the contacts. Strict mode needs them.
  Future<bool> canReadContacts();

  /// Opens Android's "Default apps" settings, for when the dialog no longer
  /// appears after the user said no twice.
  Future<void> openSettings();

  /// Setup cleanup: moves scams that are already in the phone's SMS store to
  /// the hidden store (`lib/sms/existing_sms_cleanup.dart`). Returns how many
  /// were removed. Does nothing unless SafeSMS is the default SMS app, or when
  /// all messages were already checked with the current rules.
  Future<int> cleanExisting();
}

/// [DefaultSmsRole] through the `safesms/setup` channel in `MainActivity.kt`.
class AndroidDefaultSmsRole implements DefaultSmsRole {
  /// Creates it. [channel] is for tests.
  const AndroidDefaultSmsRole({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('safesms/setup');

  final MethodChannel _channel;

  @override
  Future<bool> isHeld() async =>
      await _channel.invokeMethod<bool>('isDefaultSmsApp') ?? false;

  @override
  Future<bool> request() async =>
      await _channel.invokeMethod<bool>('requestDefaultSmsRole') ?? false;

  @override
  Future<bool> requestPermissions() async =>
      await _channel.invokeMethod<bool>('requestPermissions') ?? false;

  @override
  Future<bool> canReadContacts() async =>
      await _channel.invokeMethod<bool>('canReadContacts') ?? false;

  @override
  Future<void> openSettings() =>
      _channel.invokeMethod<void>('openDefaultAppsSettings');

  @override
  Future<int> cleanExisting() async =>
      await _channel.invokeMethod<int>('cleanExistingSms') ?? 0;
}

/// In-memory [DefaultSmsRole] for tests and for running off a phone.
class FakeDefaultSmsRole implements DefaultSmsRole {
  /// Creates the fake. [grantOnRequest] decides what [request] does.
  FakeDefaultSmsRole({this.held = false, this.grantOnRequest = true});

  /// Whether the role is currently held.
  bool held;

  /// Whether [request] grants the role.
  bool grantOnRequest;

  /// What [canReadContacts] answers.
  bool contactsAllowed = true;

  /// How many times [request] was called.
  int requests = 0;

  /// How many times [openSettings] was called.
  int settingsOpened = 0;

  /// What happened, in order: `permissions` and `clean`.
  final steps = <String>[];

  /// What [cleanExisting] reports as removed.
  int removedByClean = 0;

  @override
  Future<bool> isHeld() async => held;

  @override
  Future<bool> request() async {
    requests++;
    if (grantOnRequest) held = true;
    return held;
  }

  @override
  Future<bool> requestPermissions() async {
    steps.add('permissions');
    return true;
  }

  @override
  Future<bool> canReadContacts() async => contactsAllowed;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<int> cleanExisting() async {
    steps.add('clean');
    return removedByClean;
  }
}
