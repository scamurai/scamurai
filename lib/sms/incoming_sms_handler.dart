import 'package:flutter/foundation.dart';

import '../filter/link_finder.dart';
import '../filter/protection_mode.dart';
import '../filter/rules_sms_filter.dart';
import '../filter/sms_filter.dart';
import '../filter/whitelist.dart';
import 'hidden_store.dart';
import 'message_repository.dart';

/// Looks up the saved contact name for an address, or null when nobody has
/// it. Throws when the contacts cannot be read.
typedef ContactLookup = Future<String?> Function(String address);

/// Shows a "new message" notification for a message from [address];
/// tapping it opens that conversation.
typedef Notify =
    Future<void> Function(String address, String title, String body);

/// What happens to every incoming SMS, in Dart:
///
/// 1. look up whether the sender is a saved contact,
/// 2. ask the [SmsFilter],
/// 3. in strict mode, hide what is left from senders the user does not know,
/// 4. safe: store in the phone's SMS store and notify;
///    anything else: put in the [HiddenStore] only, and tell the guardian when
///    it is a confirmed scam.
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
    this.readMode,
    this.canReadContacts,
    this.markChecked,
    this.scamKindOf,
    this.onScamBlocked,
  });

  /// Decides safe / suspicious / malicious.
  final SmsFilter filter;

  /// Optionally refines the local verdict for links in an incoming message.
  final Future<Verdict> Function(Sms, Verdict)? checkReputation;

  /// Reads the trusted senders and websites, with the user's latest changes.
  final Future<Whitelist> Function()? readWhitelist;

  /// Reads the protection mode the user chose; null means not chosen yet,
  /// which works like [ProtectionMode.filter].
  final Future<ProtectionMode?> Function()? readMode;

  /// Whether the app may read the contacts. Without them strict mode cannot
  /// tell who the user knows.
  final Future<bool> Function()? canReadContacts;

  /// Remembers a delivered message whose links all passed the local lists and
  /// the website check, for its "Checked" label.
  final Future<void> Function({
    required String sender,
    required String body,
    required DateTime timestamp,
  })?
  markChecked;

  /// The kind of a confirmed scam, or null when the message is not one by the
  /// filter's own rules: the user may only have blocked its sender.
  final ScamKind? Function(Sms)? scamKindOf;

  /// Tells the guardian that a confirmed scam was hidden. It gets the kind and
  /// the time and nothing else of the message.
  final Future<void> Function(ScamKind kind, DateTime at)? onScamBlocked;

  /// Where safe messages are stored.
  final MessageRepository repository;

  /// Where blocked messages are kept.
  final HiddenStore hiddenStore;

  /// Contact lookup for the "Known contact" label and `Sms.isContact`.
  final ContactLookup lookupContact;

  /// Posts the notification for a safe message.
  final Notify notify;

  /// Handles one incoming SMS and returns the filter's verdict, or
  /// [Verdict.suspicious] for a message that only strict mode hid.
  ///
  /// [claim] is asked once, just before the message is stored or hidden.
  /// False means the native side already hid it after its timeout. A scam
  /// then stays hidden as it is. A safe message is still delivered, late,
  /// and its `timeout` record is taken out of the hidden store.
  /// If both the inbox and the backup fail, this throws before notifying
  /// or removing the timeout record so the native side can recover the SMS.
  ///
  /// For a picture message, [body] is the text it shows and [mms] the whole
  /// message, which can have more to check.
  Future<Verdict> handle({
    required String sender,
    required String body,
    required DateTime timestamp,
    IncomingMms? mms,
    Future<bool> Function()? claim,
  }) async {
    String? name;
    var contactsRead = true;
    try {
      name = await lookupContact(sender);
    } on Object catch (e) {
      // For the filter the sender is unknown. Strict mode steps aside below:
      // the sender may well be a contact.
      contactsRead = false;
      _log('reading the contacts failed: $e');
    }

    final toCheck = mms == null ? body : mms.content.checkedText;
    final sms = Sms(
      sender: sender,
      body: toCheck ?? '',
      timestamp: timestamp,
      isContact: name != null,
    );
    // A text nobody can check may be a scam, unless a contact sent it.
    final localVerdict = toCheck == null && !sms.isContact
        ? Verdict.suspicious
        : filter.decide(sms);
    final checkedVerdict = mms == null || mms.content.canLookUpLinks
        ? await checkReputation?.call(sms, localVerdict)
        : _withoutLookup(sms, localVerdict);
    var verdict = checkedVerdict ?? localVerdict;
    // Contacts are never checked, and a website that is only on the trusted
    // list (the server did not answer) is not checked either.
    final checked =
        !sms.isContact &&
        localVerdict == Verdict.safe &&
        checkedVerdict == Verdict.safe &&
        hasOnlyCheckableLinks(sms.body);
    // The server knows few websites, or could not answer in time. That alone
    // does not hide a message whose links all go to trusted websites. What the
    // filter hid, or the server knows as a scam, stays hidden.
    if (localVerdict == Verdict.safe &&
        verdict == Verdict.suspicious &&
        await _hasOnlyTrustedLinks(sms.body)) {
      verdict = Verdict.safe;
    }

    // Why the message is hidden, for its record; null when it is delivered.
    String? hiddenAs;
    if (verdict != Verdict.safe) {
      hiddenAs = verdict.name;
    } else if (contactsRead && await _isUnknownInStrictMode(sms)) {
      hiddenAs = unknownSenderVerdict;
      verdict = Verdict.suspicious;
    }

    if (claim != null && !await claim()) {
      if (hiddenAs != null) {
        _log('answer came after the timeout; the message stays hidden');
        return verdict;
      }
      _log('safe answer came after the timeout; delivering it late');
      // Deliver first: if taking the record out fails, nothing is lost.
      await _deliverSafe(
        sender,
        body,
        timestamp,
        name,
        checked: checked,
        mms: mms,
      );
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

    if (hiddenAs == null) {
      await _deliverSafe(
        sender,
        body,
        timestamp,
        name,
        checked: checked,
        mms: mms,
      );
    } else {
      await hiddenStore.add(
        BlockedSms(
          sender: sender,
          body: body,
          timestamp: timestamp,
          verdict: hiddenAs,
          mms: mms?.id,
          hasFiles: mms?.content.hasFiles ?? false,
        ),
        pdu: mms?.pdu,
      );
      if (verdict == Verdict.malicious) await _tellGuardian(sms, localVerdict);
    }
    return verdict;
  }

  /// Only after the scam is hidden. A failure changes nothing for the message.
  Future<void> _tellGuardian(Sms sms, Verdict localVerdict) async {
    try {
      // What the filter found safe, only the server knew as a scam website.
      final kind = localVerdict == Verdict.safe
          ? ScamKind.website
          : scamKindOf?.call(sms);
      if (kind != null) await onScamBlocked?.call(kind, sms.timestamp);
    } on Object catch (e) {
      _log('telling the guardian failed: ${e.runtimeType}');
    }
  }

  /// The answer of [checkReputation] when the server may not be asked: as if
  /// it did not answer, so a link is suspicious.
  Verdict? _withoutLookup(Sms sms, Verdict localVerdict) {
    if (checkReputation == null) return null;
    if (sms.isContact || localVerdict != Verdict.safe) return localVerdict;
    try {
      return findLinks(sms.body).isEmpty ? localVerdict : Verdict.suspicious;
    } on FormatException {
      return Verdict.suspicious;
    }
  }

  /// Whether strict mode hides [sms] because the user does not know its
  /// sender. When in doubt about the whitelist it hides (the message can be
  /// released); without access to the contacts it does not, since it would
  /// hide the user's family without a notification.
  Future<bool> _isUnknownInStrictMode(Sms sms) async {
    if (sms.isContact) return false;
    try {
      if (await readMode?.call() != ProtectionMode.strict) return false;
      if (!(await canReadContacts?.call() ?? true)) {
        _log('strict mode is off: the app may not read the contacts');
        return false;
      }
    } on Object catch (e) {
      _log('reading the protection mode failed: $e');
      return false;
    }
    try {
      final whitelist = await readWhitelist?.call();
      final trust = whitelist?.trustOf(sms.sender, isContact: false);
      return !(trust?.isKnown ?? false);
    } on Object catch (e) {
      _log('reading the whitelist failed: $e');
      return true;
    }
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

  /// Notify only after the inbox or the `save_failed` backup has a copy.
  /// A failed notification or missing [checked] label does not undo delivery.
  Future<void> _deliverSafe(
    String sender,
    String body,
    DateTime timestamp,
    String? name, {
    required bool checked,
    IncomingMms? mms,
  }) async {
    final message = Message(
      id: 'incoming-${timestamp.microsecondsSinceEpoch}',
      address: sender,
      body: body,
      timestamp: timestamp,
      isIncoming: true,
      contactName: name,
      mms: mms,
    );
    // First, because the screens look it up as soon as the message is stored.
    if (checked) {
      try {
        await markChecked?.call(
          sender: sender,
          body: body,
          timestamp: timestamp,
        );
      } on Object catch (e) {
        _log('remembering a checked SMS failed: $e');
      }
    }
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
      // Let a failed backup reach Android. It writes an error record for a
      // claimed SMS, or keeps the existing timeout for a late one. The download
      // of a picture message is still there and is tried again.
      await hiddenStore.add(
        BlockedSms(
          sender: sender,
          body: body,
          timestamp: timestamp,
          verdict: saveFailedVerdict,
          mms: mms?.id,
          hasFiles: mms?.content.hasFiles ?? false,
        ),
        pdu: mms?.pdu,
      );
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

/// [BlockedSms.verdict] of a message the filter found safe, hidden only
/// because strict mode is on and the user does not know the sender.
const unknownSenderVerdict = 'unknown_sender';
