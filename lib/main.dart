import 'package:flutter/material.dart';

import 'sms/fake_message_repository.dart';
import 'ui/app.dart';

export 'ui/app.dart' show SafeSmsApp;

void main() {
  // Fake data until A2's real repository is ready.
  runApp(SafeSmsApp(repository: FakeMessageRepository()));
}
