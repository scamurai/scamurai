import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../filter/fake_sms_filter.dart';
import '../filter/sms_filter.dart';
import 'android_message_repository.dart';
import 'hidden_store.dart';
import 'incoming_sms_handler.dart';

/// The filter every incoming SMS goes through.
///
/// TODO(app-team): swap in the Filter team's real SmsFilter on Mon 30 Nov.
const SmsFilter activeFilter = FakeSmsFilter();

/// Channel to `SmsBackgroundEngine.kt`.
const _channel = MethodChannel('safesms/background');

/// Runs inside the headless engine that `SmsBackgroundEngine.kt` starts for
/// incoming SMS (also when the app is closed). Answers each `onSms` call with
/// the verdict's name.
Future<void> runSmsBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = AndroidMessageRepository();
  Future<void> notify(String title, String body) =>
      _channel.invokeMethod<void>('notify', {'title': title, 'body': body});
  final filesDir = await _channel.invokeMethod<String>('filesDir');
  final handler = IncomingSmsHandler(
    filter: activeFilter,
    repository: repository,
    hiddenStore: HiddenStore(File('$filesDir/${HiddenStore.fileName}')),
    lookupContact: repository.contactName,
    notify: notify,
  );

  _channel.setMethodCallHandler((call) async {
    if (call.method != 'onSms') return null;
    final args = call.arguments as Map<Object?, Object?>;
    final verdict = await handler.handle(
      sender: args['sender']! as String,
      body: args['body'] as String? ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (args['timestamp']! as num).toInt(),
      ),
    );
    return verdict.name;
  });

  await _channel.invokeMethod<void>('ready');
}
