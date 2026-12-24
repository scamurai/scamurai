import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../filter/organisation_links.dart';
import '../filter/protection_mode.dart';
import '../filter/reputation_filter.dart';
import '../filter/rules_sms_filter.dart';
import '../filter/whitelist.dart';
import 'blocked_senders.dart';
import 'checked_messages.dart';
import 'cleanup_record.dart';
import 'existing_sms_cleanup.dart';
import 'hidden_messages.dart';
import 'hidden_store.dart';
import 'incoming_sms_handler.dart';
import 'release_hidden_sms.dart';
import 'undecided_messages.dart';

/// Channel to `SmsBackgroundEngine.kt`.
const _channel = MethodChannel('safesms/background');

/// Runs inside the headless engine that `SmsBackgroundEngine.kt` starts for
/// incoming SMS (also when the app is closed). Answers each `onSms` call with
/// the verdict's name, and `cleanExisting` with how many existing messages
/// the setup cleanup removed.
///
/// If it cannot start, it says so, and the native side starts it again.
Future<void> runSmsBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await _start();
  } on Object catch (e) {
    await _channel.invokeMethod<void>('startFailed', '$e');
  }
}

Future<void> _start() async {
  // Load assets once per background engine, before declaring it ready.
  final assets = await Future.wait([
    rootBundle.loadString(RulesSmsFilter.rulesAsset),
    rootBundle.loadString(RulesSmsFilter.blocklistAsset),
    rootBundle.loadString(BundledWhitelist.sendersAsset),
    rootBundle.loadString(BundledWhitelist.websitesAsset),
    rootBundle.loadString(OrganisationLinks.namesAsset),
  ]);
  final activeFilter = RulesSmsFilter.fromJson(
    assets[0],
    assets[1],
    organisations: OrganisationLinks.fromJson(assets[4], assets[3]),
  );
  final bundledWhitelist = BundledWhitelist.fromJson(assets[2], assets[3]);
  final reputation = ReputationFilter.fromEndpoint(
    const String.fromEnvironment('REPUTATION_ENDPOINT'),
  );
  Future<void> notify(String address, String title, String body) =>
      _channel.invokeMethod<void>('notify', {
        'address': address,
        'title': title,
        'body': body,
      });
  final filesDir = await _channel.invokeMethod<String>('filesDir');
  final hiddenStore = HiddenStore(
    File('$filesDir/${HiddenStore.fileName}'),
    cipher: _channel,
  );
  final released = ReleasedMessages(
    File('$filesDir/${ReleasedMessages.fileName}'),
  );
  final repository = BackgroundMessageRepository(
    hiddenStore: hiddenStore,
    released: released,
  );
  serveHiddenMessages(hiddenStore, release: repository.release);
  final personalWhitelist = PersonalWhitelistStore(
    File('$filesDir/${PersonalWhitelistStore.fileName}'),
  );
  final modeStore = ProtectionModeStore(
    File('$filesDir/${ProtectionModeStore.fileName}'),
  );
  Future<bool> canReadContacts() async =>
      await _channel.invokeMethod<bool>('canReadContacts') ?? false;
  final handler = IncomingSmsHandler(
    // Not for the cleanup below: blocking a sender hides new messages only.
    filter: BlockedSendersFilter(
      activeFilter,
      BlockedSendersStore(File('$filesDir/${BlockedSendersStore.fileName}')),
    ),
    checkReputation: reputation?.check,
    readWhitelist: () async =>
        Whitelist(bundledWhitelist, await personalWhitelist.read()),
    readMode: modeStore.read,
    canReadContacts: canReadContacts,
    markChecked: CheckedMessages(
      File('$filesDir/${CheckedMessages.fileName}'),
    ).add,
    repository: repository,
    hiddenStore: hiddenStore,
    lookupContact: repository.lookupContact,
    notify: notify,
  );

  final cleanupRecord = CleanupRecord(
    File('$filesDir/${CleanupRecord.fileName}'),
    changes: File('$filesDir/${CleanupRecord.changesFileName}'),
    rules: [assets[0], assets[1]],
  );

  _channel.setMethodCallHandler((call) async {
    if (call.method == 'cleanExisting') {
      return cleanExistingSms(
        filter: activeFilter.withoutOrganisations,
        hiddenStore: hiddenStore,
        released: released,
        readInbox: repository.inbox,
        delete: repository.delete,
        canReadContacts: canReadContacts,
        lookupContact: repository.lookupContact,
        record: cleanupRecord,
      );
    }
    if (call.method != 'onSms') return null;
    final args = call.arguments as Map<Object?, Object?>;
    final verdict = await handler.handle(
      sender: args['sender']! as String,
      body: args['body'] as String? ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (args['timestamp']! as num).toInt(),
      ),
      claim: () async =>
          await _channel.invokeMethod<bool>('claim', args['id']) ?? false,
    );
    return verdict.name;
  });

  await _channel.invokeMethod<void>('ready');
  // Only now: reading many hidden messages takes seconds, and an incoming SMS
  // must not wait for that.
  unawaited(_tidyHiddenStore(hiddenStore, handler, repository));
}

/// Encrypts plain lines, deletes expired messages, and checks again the ones
/// that were hidden without a decision. What fails runs again at the next
/// start.
Future<void> _tidyHiddenStore(
  HiddenStore hiddenStore,
  IncomingSmsHandler handler,
  BackgroundMessageRepository repository,
) async {
  try {
    await hiddenStore.sealPlainLines();
  } on Object catch (e) {
    debugPrint('SafeSMS: sealing old hidden-store lines failed: $e');
  }
  try {
    final startedAt = await _channel.invokeMethod<int>('processStartedAt');
    final undecided = UndecidedMessages(
      before: DateTime.fromMillisecondsSinceEpoch(startedAt!),
    );
    await hiddenStore.purgeExpired(onKept: undecided.collect);
    await undecided.checkAgain(
      handler: handler,
      hiddenStore: hiddenStore,
      readMessages: repository.readMessages,
    );
  } on Object catch (e) {
    debugPrint('SafeSMS: tidying the hidden store failed: $e');
  }
}
