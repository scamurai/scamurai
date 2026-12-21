import 'package:flutter/foundation.dart';

import '../filter/sms_filter.dart';
import '../filter/whitelist.dart';
import 'hidden_store.dart';
import 'message_repository.dart';

/// Looks up the saved contact name for an address, or null.
typedef ContactLookup = Future<String?> Function(String address);

/// Shows a "new message" notification for a message from [address];
/// tapping it opens that conversation.
typedef Notify =
    Future<void> Function(String address, String title, String body);

/// What happens to every incoming SMS, in Dart:
///
/// 1. look up whether the sender is a saved contact,
/// 2. ask the [SmsFilter],
/// 3. safe: store in the phone's SMS store and notify;
///    anything else: put in the [HiddenStore] only.
///
/// Pure logic with injected parts, so it is tested without a phone.
class IncomingSmsHandler {
  /// Creates the handler.
  IncomingSmsHandler({
    required this.filter,
    required this.repository,
    required this.hiddenStore,
    required this.lookupContact,
    required this.notify,
    this.checkReputation,
    this.readWhitelist,
  });

  /// Decides safe / suspicious / malicious.
  final SmsFilter filter;

  /// Optionally refines the local verdict for links in an incoming message.
  final Future<Verdict> Function(Sms, Verdict)? checkReputation;

  /// Reads the trusted senders and websites, with the user's latest changes.
  final Future<Whitelist> Function()? readWhitelist;

  /// Where safe messages are stored.
  final MessageRepository repository;

  /// Where blocked messages are kept.
  final HiddenStore hiddenStore;

  /// Contact lookup for the "Known contact" label and `Sms.isContact`.
  final ContactLookup lookupContact;

  /// Posts the notification for a safe message.
  final Notify notify;

  /// Handles one incoming SMS and returns the filter's verdict.
  ///
  /// [claim] is asked once, just before the message is stored or hidden.
  /// False means the native side already hid it after its timeout. A scam
  /// then stays hidden as it is. A safe message is still delivered, late,
  /// and its `timeout` record is taken out of the hidden store.
  Future<Verdict> handle({
    required String sender,
    required String body,
    required DateTime timestamp,
    Future<bool> Function()? claim,
  }) async {
    String? name;
    try {
      name = await lookupContact(sender);
    } on Object {
      name = null; // No contacts permission: treat as unknown.
    }

    final sms = Sms(
      sender: sender,
      body: body,
      timestamp: timestamp,
      isContact: name != null,
    );
    final localVerdict = filter.decide(sms);
    var verdict =
        await checkReputation?.call(sms, localVerdict) ?? localVerdict;
    // The server knows few websites, or could not answer in time. That alone
    // does not hide a message whose links all go to trusted websites. What the
    // filter hid, or the server knows as a scam, stays hidden.
    if (localVerdict == Verdict.safe &&
        verdict == Verdict.suspicious &&
        await _hasOnlyTrustedLinks(body)) {
      verdict = Verdict.safe;
    }

    if (claim != null && !await claim()) {
      if (verdict != Verdict.safe) {
        _log('answer came after the timeout; the message stays hidden');
        return verdict;
      }
      _log('safe answer came after the timeout; delivering it late');
      // Deliver first: if taking the record out fails, nothing is lost.
      await _deliverSafe(sender, body, timestamp, name);
      try {
        await hiddenStore.remove(
          BlockedSms(
            sender: sender,
            body: body,
            timestamp: timestamp,
            verdict: 'timeout',
          ),
        );
      } on Object catch (e) {
        _log('removing the timeout record failed: $e');
      }
      return verdict;
    }

    if (verdict == Verdict.safe) {
      await _deliverSafe(sender, body, timestamp, name);
    } else {
      await hiddenStore.add(
        BlockedSms(
          sender: sender,
          body: body,
          timestamp: timestamp,
          verdict: verdict.name,
        ),
      );
    }
    return verdict;
  }

  Future<bool> _hasOnlyTrustedLinks(String body) async {
    try {
      final whitelist = await readWhitelist?.call();
      return whitelist != null && whitelist.trustsLinksIn(body);
    } on Object catch (e) {
      _log('reading the whitelist failed: $e');
      return false;
    }
  }

  /// Stores and notifies a safe message. A safe message must never end up
  /// hidden, so failures here do not escape (an escaping error would make the
  /// native side hide the message as "error"):
  ///
  /// - saving is tried twice; if it still fails, the message is kept in the
  ///   [HiddenStore] as `save_failed` so it can be recovered, and the
  ///   notification still shows its text;
  /// - a failed notification is only logged; the message is already stored.
  Future<void> _deliverSafe(
    String sender,
    String body,
    DateTime timestamp,
    String? name,
  ) async {
    final message = Message(
      id: 'incoming-${timestamp.microsecondsSinceEpoch}',
      address: sender,
      body: body,
      timestamp: timestamp,
      isIncoming: true,
      contactName: name,
    );
    var saved = false;
    for (var attempt = 0; attempt < 2 && !saved; attempt++) {
      try {
        await repository.saveIncoming(message);
        saved = true;
      } on Object catch (e) {
        _log('saving a safe SMS failed (attempt ${attempt + 1}): $e');
      }
    }
    if (!saved) {
      try {
        await hiddenStore.add(
          BlockedSms(
            sender: sender,
            body: body,
            timestamp: timestamp,
            verdict: saveFailedVerdict,
          ),
        );
      } on Object catch (e) {
        _log('keeping an unsaved safe SMS failed: $e');
      }
    }
    try {
      await notify(sender, name ?? sender, body);
    } on Object catch (e) {
      _log('notifying a safe SMS failed: $e');
    }
  }

  void _log(String text) => debugPrint('SafeSMS: $text');
}

/// [BlockedSms.verdict] of a safe message the phone's SMS store refused.
/// It was not a scam; a later recovery screen should give it back.
const saveFailedVerdict = 'save_failed';
