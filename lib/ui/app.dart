import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../setup/default_sms_role.dart';
import '../sms/message_repository.dart';
import 'home_gate.dart';
import 'inbox_screen.dart';
import 'theme.dart';

/// Root widget: Hebrew, right-to-left, the SafeSMS theme. Opens on the
/// setup screen until SafeSMS is the default SMS app, then on the inbox.
class SafeSmsApp extends StatelessWidget {
  /// Creates the app on [repository]. Without a [role] it skips setup and
  /// opens straight on the inbox (fake data, tests).
  const SafeSmsApp({super.key, required this.repository, this.role});

  /// Where every screen reads messages from.
  final MessageRepository repository;

  /// The default-SMS-app role, or null to skip setup.
  final DefaultSmsRole? role;

  @override
  Widget build(BuildContext context) {
    final role = this.role;
    return MaterialApp(
      title: 'SafeSMS',
      debugShowCheckedModeBanner: false,
      theme: buildSafeSmsTheme(),
      locale: const Locale('he'),
      supportedLocales: const [Locale('he')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: role == null
          ? InboxScreen(repository: repository)
          : HomeGate(role: role, repository: repository),
    );
  }
}
