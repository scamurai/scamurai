import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../filter/organisation_links.dart';
import '../filter/protection_mode.dart';
import '../filter/reputation_filter.dart';
import '../filter/rules_sms_filter.dart';
import '../filter/whitelist.dart';
import '../lists/signed_lists.dart';
import 'blocked_senders.dart';
import 'checked_messages.dart';
import 'cleanup_record.dart';
import 'existing_sms_cleanup.dart';
import 'hidden_messages.dart';
import 'hidden_store.dart';
import 'incoming_sms_handler.dart';
import 'release_hidden_sms.dart';

/// Channel to `SmsBackgroundEngine.kt`.
const _channel = MethodChannel('safesms/background');

/// Runs inside the headless engine that `SmsBackgroundEngine.kt` starts for
/// incoming SMS (also when the app is closed). Answers each `onSms` call with
/// the verdict's name, and `cleanExisting` with how many existing messages
/// the setup cleanup removed.
Future<void> runSmsBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load assets once per background engine, before declaring it ready.
  final assets = await Future.wait([
    rootBundle.loadString(RulesSmsFilter.rulesAsset),
    rootBundle.loadString(RulesSmsFilter.blocklistAsset),
    rootBundle.loadString(BundledWhitelist.sendersAsset),
    rootBundle.loadString(BundledWhitelist.websitesAsset),
    rootBundle.loadString(OrganisationLinks.namesAsset),
  ]);
  final organisations = OrganisationLinks.fromJson(assets[4], assets[3]);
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
  final lists = await SignedLists.configured(Directory('$filesDir'));
  final hiddenStore = HiddenStore(
    File('$filesDir/${HiddenStore.fileName}'),
    cipher: _channel,
  );
  try {
    await hiddenStore.sealPlainLines();
  } on Object catch (e) {
    // Receiving SMS must still start; the lines are sealed on the next start.
    debugPrint('SafeSMS: sealing old hidden-store lines failed: $e');
  }
  try {
    await hiddenStore.purgeExpired();
  } on Object catch (e) {
    // Same: receiving SMS comes first; the purge runs again on the next start.
    debugPrint('SafeSMS: deleting expired hidden-store lines failed: $e');
  }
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
  IncomingSmsHandler makeHandler(
    RulesSmsFilter filter,
    BundledWhitelist bundledWhitelist,
  ) => IncomingSmsHandler(
    // Not for the cleanup below: blocking a sender hides new messages only.
    filter: BlockedSendersFilter(
      filter,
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

  // Build the filter, its cleanup record and the handler from one snapshot.
  int? version;
  late RulesSmsFilter activeFilter;
  late CleanupRecord cleanupRecord;
  late IncomingSmsHandler handler;
  Future<void> loadLists() async {
    final snapshot = await lists?.current();
    final next = snapshot?.version ?? 0;
    if (version != null && next <= version!) return;
    final domains = snapshot?.blocklistFor(assets[1]) ?? assets[1];
    activeFilter = RulesSmsFilter.fromJson(
      assets[0],
      domains,
      organisations: organisations,
    );
    cleanupRecord = CleanupRecord(
      File('$filesDir/${CleanupRecord.fileName}'),
      changes: File('$filesDir/${CleanupRecord.changesFileName}'),
      rules: [assets[0], domains],
    );
    handler = makeHandler(
      activeFilter,
      BundledWhitelist.fromJson(snapshot?.sendersJson ?? assets[2], assets[3]),
    );
    version = next;
  }

  await loadLists();

  _channel.setMethodCallHandler((call) async {
    if (call.method != 'onSms' && call.method != 'cleanExisting') return null;
    await loadLists();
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
}
