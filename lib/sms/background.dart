import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../filter/organisation_links.dart';
import '../filter/protection_mode.dart';
import '../filter/reputation_filter.dart';
import '../filter/rules_sms_filter.dart';
import '../filter/whitelist.dart';
import '../guardian/guardian.dart';
import '../guardian/guardian_alerts.dart';
import '../lists/signed_lists.dart';
import 'blocked_senders.dart';
import 'checked_messages.dart';
import 'cleanup_record.dart';
import 'existing_sms_cleanup.dart';
import 'hidden_messages.dart';
import 'hidden_store.dart';
import 'incoming_sms_handler.dart';
import 'message_repository.dart';
import 'mms_receiver.dart';
import 'release_hidden_sms.dart';
import 'undecided_messages.dart';

/// Channel to `SmsBackgroundEngine.kt`.
const _channel = MethodChannel('safesms/background');

/// Runs inside the headless engine that `SmsBackgroundEngine.kt` starts for
/// incoming SMS (also when the app is closed). Answers each `onSms` call with
/// the verdict's name, `cleanExisting` with how many existing messages the setup
/// cleanup removed, and `onMms` with how many picture messages are still not
/// downloaded.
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
  final alerts = GuardianAlerts(
    store: GuardianStore(File('$filesDir/${GuardianStore.fileName}')),
    file: File('$filesDir/${GuardianAlerts.fileName}'),
    send: repository.send,
  );
  Future<bool> canReadContacts() async =>
      await _channel.invokeMethod<bool>('canReadContacts') ?? false;

  // Both live and recovered messages use the latest verified snapshot.
  late RulesSmsFilter activeFilter;
  late Future<Whitelist> Function() readWhitelist;
  final lookupContact = repository.lookupContact;
  IncomingSmsHandler newHandler({
    required MessageRepository repository,
    required HiddenStore hiddenStore,
    bool Function()? mayNotify,
  }) => IncomingSmsHandler(
    // Not for the cleanup below: blocking a sender hides new messages only.
    filter: BlockedSendersFilter(
      activeFilter,
      BlockedSendersStore(File('$filesDir/${BlockedSendersStore.fileName}')),
    ),
    checkReputation: reputation?.check,
    readWhitelist: readWhitelist,
    readMode: modeStore.read,
    canReadContacts: canReadContacts,
    markChecked: CheckedMessages(
      File('$filesDir/${CheckedMessages.fileName}'),
    ).add,
    scamKindOf: activeFilter.kindOf,
    onScamBlocked: (kind, at) async {
      if (mayNotify?.call() ?? true) await alerts.scamBlocked(kind, at);
    },
    repository: repository,
    hiddenStore: hiddenStore,
    lookupContact: lookupContact,
    notify: (address, title, body) async {
      if (mayNotify?.call() ?? true) await notify(address, title, body);
    },
  );

  // Build the filter, its cleanup record and the handler from one snapshot.
  int? version;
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
    final bundledWhitelist = BundledWhitelist.fromJson(
      snapshot?.sendersJson ?? assets[2],
      assets[3],
    );
    readWhitelist = () async =>
        Whitelist(bundledWhitelist, await personalWhitelist.read());
    handler = newHandler(repository: repository, hiddenStore: hiddenStore);
    version = next;
  }

  await loadLists();

  final mms = MmsReceiver(
    folder: Directory('$filesDir/${MmsReceiver.folderName}'),
    handler: () => handler,
    hiddenStore: hiddenStore,
    phone: _AndroidMmsPhone(repository),
  );

  _channel.setMethodCallHandler((call) async {
    if (!const {'onSms', 'onMms', 'cleanExisting'}.contains(call.method)) {
      return null;
    }
    await loadLists();
    if (call.method == 'onMms') return mms.process();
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
  // Picture messages that could not be downloaded before.
  unawaited(mms.process());
  // Only now: reading many hidden messages takes seconds, and an incoming SMS
  // must not wait for that.
  unawaited(
    _tidyHiddenStore(hiddenStore, (before) async {
      // A list update may have finished while old records were being sealed.
      await loadLists();
      await checkUndecidedAgain(
        before: before,
        hiddenStore: hiddenStore,
        readMessages: repository.readMessages,
        save: repository.saveIncomingInTurn,
        newHandler: newHandler,
      );
    }),
  );
}

/// Encrypts plain lines, checks messages again that were hidden without a
/// decision ([checkAgain]), and deletes expired ones. What fails runs again
/// at the next start.
Future<void> _tidyHiddenStore(
  HiddenStore hiddenStore,
  Future<void> Function(DateTime processStartedAt) checkAgain,
) async {
  Future<void> step(String name, Future<void> Function() run) async {
    try {
      await run();
    } on Object catch (e) {
      debugPrint('SafeSMS: $name failed: $e');
    }
  }

  await step('sealing old hidden-store lines', hiddenStore.sealPlainLines);
  await step('checking undecided messages again', () async {
    final startedAt = await _channel.invokeMethod<int>('processStartedAt');
    await checkAgain(DateTime.fromMillisecondsSinceEpoch(startedAt!));
  });
  await step('deleting expired hidden messages', hiddenStore.purgeExpired);
}

/// [MmsPhone] through `MmsTransport.kt` and the phone's message store.
class _AndroidMmsPhone implements MmsPhone {
  const _AndroidMmsPhone(this._repository);

  final BackgroundMessageRepository _repository;

  @override
  Future<void> download(String name, String url, int subscription) =>
      _channel.invokeMethod<void>('downloadMms', {
        'name': name,
        'url': url,
        'subscription': subscription,
      });

  @override
  Future<void> acknowledge(
    String name,
    String url,
    int subscription,
    Uint8List pdu,
  ) => _channel.invokeMethod<void>('acknowledgeMms', {
    'name': name,
    'url': url,
    'subscription': subscription,
    'pdu': pdu,
  });

  @override
  Future<bool> appendsTransactionId(int subscription) async => (await _channel
      .invokeMethod<bool>('mmsAppendsTransactionId', subscription))!;

  @override
  Future<bool> isSaved(String id) => _repository.hasMms(id);
}
