import 'dart:io';

import 'package:flutter/material.dart';

import 'sms/android_message_repository.dart';
import 'sms/fake_message_repository.dart';
import 'sms/message_repository.dart';
import 'ui/app.dart';

export 'ui/app.dart' show SafeSmsApp;

/// Run with `--dart-define=FAKE_SMS=true` to use the Hebrew sample data
/// instead of the phone's SMS store.
const _useFake = bool.fromEnvironment('FAKE_SMS');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final MessageRepository repository = Platform.isAndroid && !_useFake
      ? AndroidMessageRepository()
      : FakeMessageRepository();
  runApp(SafeSmsApp(repository: repository));
}
