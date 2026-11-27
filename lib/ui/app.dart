import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../setup/default_sms_role.dart';
import '../sms/message_repository.dart';
import 'home_gate.dart';
import 'inbox_screen.dart';
import 'theme.dart';

/// The languages SafeSMS speaks. Both are right-to-left.
const supportedLanguages = [Locale('he'), Locale('ar')];

/// Picks the app's language from the phone's languages, in the user's order
/// of preference: the first Hebrew or Arabic one wins; otherwise Hebrew.
Locale pickLocale(List<Locale>? phoneLocales) {
  for (final locale in phoneLocales ?? const <Locale>[]) {
    if (locale.languageCode == 'ar') return const Locale('ar');
    if (locale.languageCode == 'he' || locale.languageCode == 'iw') {
      return const Locale('he');
    }
  }
  return const Locale('he');
}

/// Root widget: Hebrew or Arabic (from the phone's language), right-to-left,
/// the SafeSMS theme. Opens on the setup screen until SafeSMS is the default
/// SMS app, then on the inbox.
class SafeSmsApp extends StatelessWidget {
  /// Creates the app on [repository]. Without a [role] it skips setup and
  /// opens straight on the inbox (fake data, tests).
  const SafeSmsApp({
    super.key,
    required this.repository,
    this.role,
    this.locale,
  });

  /// Where every screen reads messages from.
  final MessageRepository repository;

  /// The default-SMS-app role, or null to skip setup.
  final DefaultSmsRole? role;

  /// Forces a language (for tests); null follows the phone.
  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    final role = this.role;
    return MaterialApp(
      title: 'SafeSMS',
      debugShowCheckedModeBanner: false,
      theme: buildSafeSmsTheme(),
      locale: locale,
      supportedLocales: supportedLanguages,
      localeListResolutionCallback: (locales, supported) => pickLocale(locales),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: role == null
          ? InboxScreen(repository: repository)
          : HomeGate(role: role, repository: repository),
    );
  }
}
