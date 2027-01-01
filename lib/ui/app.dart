import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../contacts/contacts_repository.dart';
import '../filter/protection_mode.dart';
import '../guardian/guardian.dart';
import '../setup/default_sms_role.dart';
import '../setup/pin_store.dart';
import '../sms/hidden_messages.dart';
import '../sms/message_repository.dart';
import '../sms/release_hidden_sms.dart';
import 'guardian_settings.dart';
import 'home_gate.dart';
import 'inbox_screen.dart';
import 'message_trust.dart';
import 'mode_screen.dart';
import 'message_links.dart';
import 'notification_taps.dart';
import 'pin_gate.dart';
import 'report_button.dart';
import 'scam_link_warning.dart';
import 'spam_folder_screen.dart';
import 'strings.dart';
import 'theme.dart';
import 'whitelist_scope.dart';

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
    this.contacts,
    this.role,
    this.notificationTaps,
    this.whitelist,
    this.checkedMessages,
    this.scamWebsites,
    this.modeStore,
    this.pinStore,
    this.hiddenMessages,
    this.released,
    this.checkWebsite,
    this.reports,
    this.guardian,
    this.locale,
  });

  /// Where every screen reads messages from.
  final MessageRepository repository;

  /// Searched on the new-message screen; null uses sample contacts.
  final ContactsRepository? contacts;

  /// Taps on "new message" notifications; null means none (tests).
  final NotificationTaps? notificationTaps;

  /// The default-SMS-app role, or null to skip setup.
  final DefaultSmsRole? role;

  /// The trusted senders and websites; null hides their buttons.
  final WhitelistController? whitelist;

  /// Which messages passed the link checks; null means none (sample data).
  final CheckedMessagesController? checkedMessages;

  /// The known scam websites; null means no warnings (tests).
  final ScamWebsitesController? scamWebsites;

  /// Keeps the protection mode; null means the user is not asked for one.
  final ProtectionModeStore? modeStore;

  /// Keeps the PIN; null opens the settings without one (tests).
  final PinStore? pinStore;

  /// What the spam folder shows; null hides its button.
  final HiddenMessages? hiddenMessages;

  /// Which messages were released from the spam folder: the links of a
  /// released scam stay closed. Null without a spam folder.
  final ReleasedMessages? released;

  /// Asks the server about a website before the mini browser loads it; null
  /// without a server.
  final CheckWebsite? checkWebsite;

  /// Reports websites and blocks senders; null hides the report buttons.
  final ReportController? reports;

  /// Names and removes the guardian; null hides the setting.
  final GuardianController? guardian;

  /// Forces a language (for tests); null follows the phone.
  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    final role = this.role;
    final contacts = this.contacts ?? FakeContactsRepository();
    final taps = notificationTaps;
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: buildSafeSmsTheme(),
      locale: locale,
      supportedLocales: supportedLanguages,
      localeListResolutionCallback: (locales, supported) => pickLocale(locales),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Around the navigator, so every screen finds it.
      builder: (context, child) => WhitelistScope(
        controller: whitelist,
        child: CheckedMessagesScope(
          controller: checkedMessages,
          child: ModeScope(
            store: modeStore,
            canReadContacts: role?.canReadContacts,
            child: PinScope(
              store: pinStore,
              child: HiddenMessagesScope(
                messages: hiddenMessages,
                child: ReportScope(
                  controller: reports,
                  child: ScamWebsitesScope(
                    controller: scamWebsites,
                    child: LinkScope(
                      contacts: contacts,
                      released: released,
                      checkWebsite: checkWebsite,
                      child: GuardianScope(
                        controller: guardian,
                        contacts: contacts,
                        child: child!,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      home: role == null
          ? InboxScreen(
              repository: repository,
              contacts: contacts,
              notificationTaps: taps,
            )
          : HomeGate(
              role: role,
              repository: repository,
              contacts: contacts,
              notificationTaps: taps,
              modeStore: modeStore,
            ),
    );
  }
}
