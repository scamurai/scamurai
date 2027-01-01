import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'contacts/contacts_repository.dart';
import 'filter/protection_mode.dart';
import 'filter/reputation_filter.dart';
import 'filter/whitelist.dart';
import 'guardian/guardian.dart';
import 'lists/list_updates.dart';
import 'lists/signed_lists.dart';
import 'setup/app_files.dart';
import 'setup/default_sms_role.dart';
import 'setup/pin_store.dart';
import 'sms/android_message_repository.dart';
import 'sms/background.dart';
import 'sms/blocked_senders.dart';
import 'sms/checked_messages.dart';
import 'sms/fake_message_repository.dart';
import 'sms/hidden_messages.dart';
import 'sms/message_repository.dart';
import 'sms/website_report.dart';
import 'sms/release_hidden_sms.dart';
import 'ui/app.dart';
import 'ui/message_trust.dart';
import 'ui/notification_taps.dart';
import 'ui/report_button.dart';
import 'ui/scam_link_warning.dart';
import 'ui/strings.dart';
import 'ui/whitelist_scope.dart';

export 'ui/app.dart' show SafeSmsApp;

/// Run with `--dart-define=FAKE_SMS=true` to use the Hebrew sample data
/// instead of the phone's SMS store.
const _useFake = bool.fromEnvironment('FAKE_SMS');

/// Our server, for what the user starts: reporting a website, and opening a
/// link in the mini browser. A release can set it and still leave the automatic
/// check of incoming messages (REPUTATION_ENDPOINT) off.
const _server = String.fromEnvironment(
  'REPORT_ENDPOINT',
  defaultValue: String.fromEnvironment('REPUTATION_ENDPOINT'),
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      Strings.appName,
    ], await rootBundle.loadString('LICENSE'));
    yield LicenseEntryWithLineBreaks([
      'Flutter Android template and launcher artwork',
    ], await rootBundle.loadString('docs/licenses/flutter-template.txt'));
    yield LicenseEntryWithLineBreaks([
      'Material Icons',
    ], await rootBundle.loadString('docs/licenses/material-icons.txt'));
  });
  final onPhone = Platform.isAndroid && !_useFake;
  final MessageRepository repository = onPhone
      ? AndroidMessageRepository()
      : FakeMessageRepository();
  File appFile(String name) => File('${appFilesDirectory().path}/$name');
  final lists = onPhone ? SignedLists.configured(appFilesDirectory()) : null;
  final assets = lists == null ? null : SignedListAssets(lists);
  final scamWebsites = ScamWebsitesController(assets: assets)..load();
  final whitelist = lists != null
      ? WhitelistController(
          PersonalWhitelistStore(appFile(PersonalWhitelistStore.fileName)),
          assets: assets,
        )
      : null;
  if (whitelist != null) {
    whitelist.load();
    scheduleListUpdates(lists!, () async {
      await Future.wait([scamWebsites.load(), whitelist.load()]);
    });
  }
  final checkedMessages = onPhone
      ? CheckedMessagesController(
          CheckedMessages(appFile(CheckedMessages.fileName)),
          newMessages: repository.newMessages,
        )
      : null;
  checkedMessages?.load();
  final reputation = onPhone
      ? ReputationFilter.fromEndpoint(
          _server,
          // Longer than for an SMS: the user waits for a page, and a slow
          // connection must not let a scam website through.
          timeout: const Duration(seconds: 3),
          // For a live test against a server on the computer.
          allowLoopbackHttp: kDebugMode,
        )
      : null;
  runApp(
    SafeSmsApp(
      repository: repository,
      contacts: onPhone ? const AndroidContactsRepository() : null,
      role: onPhone ? const AndroidDefaultSmsRole() : null,
      notificationTaps: onPhone ? AndroidNotificationTaps() : null,
      whitelist: whitelist,
      checkedMessages: checkedMessages,
      scamWebsites: scamWebsites,
      modeStore: onPhone
          ? ProtectionModeStore(appFile(ProtectionModeStore.fileName))
          : null,
      pinStore: onPhone ? PinStore(appFile(PinStore.fileName)) : null,
      hiddenMessages: onPhone ? const BackgroundHiddenMessages() : null,
      guardian: onPhone
          ? GuardianController(
              GuardianStore(appFile(GuardianStore.fileName)),
              repository,
            )
          : null,
      released: onPhone
          ? ReleasedMessages(appFile(ReleasedMessages.fileName))
          : null,
      checkWebsite: reputation?.checkWebsite,
      reports: onPhone
          ? ReportController(
              WebsiteReporter(
                _server,
                // For a live test against a server on the computer.
                allowLoopbackHttp: kDebugMode,
              ),
              BlockedSendersStore(appFile(BlockedSendersStore.fileName)),
            )
          : null,
    ),
  );
}

/// Entry point of the headless engine that decides incoming SMS
/// (`SmsBackgroundEngine.kt` starts it by this name; keep the pragma).
@pragma('vm:entry-point')
Future<void> smsBackgroundMain() => runSmsBackground();

/// Android starts this entry point for both startup and periodic downloads.
@pragma('vm:entry-point')
Future<void> listUpdateMain() => runListUpdate();
