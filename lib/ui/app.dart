import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../sms/message_repository.dart';
import 'inbox_screen.dart';
import 'theme.dart';

/// Root widget: Hebrew, right-to-left, the SafeSMS theme, opening on the
/// inbox.
class SafeSmsApp extends StatelessWidget {
  /// Creates the app on [repository].
  const SafeSmsApp({super.key, required this.repository});

  /// Where every screen reads messages from.
  final MessageRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SafeSMS',
      debugShowCheckedModeBanner: false,
      theme: buildSafeSmsTheme(),
      locale: const Locale('he'),
      supportedLocales: const [Locale('he')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: InboxScreen(repository: repository),
    );
  }
}
