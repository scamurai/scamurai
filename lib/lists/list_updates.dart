import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../filter/rules_sms_filter.dart';
import '../filter/whitelist.dart';
import '../setup/app_files.dart';
import 'signed_lists.dart';

const _channel = MethodChannel('safesms/lists');
const _port = 'safesms/lists/updated';

/// Only Android's real SMS app starts the jobs. Keep startup independent of
/// the download, even if Android cannot schedule background work right now.
Future<void> scheduleListUpdates(
  Future<SignedLists?> lists,
  Future<void> Function() reload,
) async {
  if (await lists == null) return;
  final updates = ReceivePort();
  IsolateNameServer.removePortNameMapping(_port);
  IsolateNameServer.registerPortWithName(updates.sendPort, _port);
  updates.listen((_) => reload());
  try {
    await _channel.invokeMethod<void>('schedule');
  } on PlatformException {
    debugPrint('SafeSMS: list refresh could not be scheduled');
  }
}

/// Entry point for the short-lived Android job, separate from SMS delivery.
Future<void> runListUpdate() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final lists = await SignedLists.configured(appFilesDirectory());
    if (lists != null && await lists.refresh()) {
      IsolateNameServer.lookupPortByName(_port)?.send(true);
    }
  } finally {
    await _channel.invokeMethod<void>('finished');
  }
}

/// Supply the screens with the same senders and scam sites as the SMS engine.
/// Personal entries and bundled trusted websites still use their usual stores.
class SignedListAssets extends AssetBundle {
  SignedListAssets(this.lists);

  final Future<SignedLists?> lists;

  @override
  Future<ByteData> load(String key) async {
    if (key == BundledWhitelist.sendersAsset ||
        key == RulesSmsFilter.blocklistAsset) {
      final snapshot = await (await lists)?.current();
      if (snapshot != null) {
        final json = key == BundledWhitelist.sendersAsset
            ? snapshot.sendersJson
            : snapshot.domainsJson;
        return ByteData.sublistView(utf8.encode(json));
      }
    }
    return rootBundle.load(key);
  }
}
