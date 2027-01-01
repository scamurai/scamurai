import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../contacts/contacts_repository.dart';
import '../filter/link_finder.dart';
import '../filter/sender_trust.dart';
import '../filter/whitelist.dart';
import '../filter/sms_filter.dart' show Verdict;
import '../sms/message_repository.dart';
import '../sms/release_hidden_sms.dart';
import 'format.dart';
import 'message_trust.dart';
import 'mini_browser_screen.dart';
import 'report_button.dart';
import 'scam_link_warning.dart';
import 'strings.dart';
import 'trust_sender_bar.dart';
import 'widgets.dart';

/// Handled by `MainActivity`.
const _channel = MethodChannel('safesms/links');

/// Asks the server about one website, by its name only.
/// See `ReputationFilter.checkWebsite`.
typedef CheckWebsite = Future<Verdict?> Function(String host);

/// Gives the conversation and the mini browser what they need to decide about
/// a link: the phone's contacts, which messages were released from the spam
/// folder, and the check of a website.
class LinkScope extends InheritedWidget {
  /// Provides [contacts] and [released] to [child].
  const LinkScope({
    super.key,
    required this.contacts,
    required this.released,
    this.checkWebsite,
    required super.child,
  });

  /// The phone's contacts.
  final ContactsRepository contacts;

  /// The released messages; null when the app runs without a spam folder.
  final ReleasedMessages? released;

  /// Null when the app has no server.
  final CheckWebsite? checkWebsite;

  /// The scope, or null without one (tests of one screen).
  static LinkScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LinkScope>();

  @override
  bool updateShouldNotify(LinkScope old) =>
      contacts != old.contacts ||
      released != old.released ||
      checkWebsite != old.checkWebsite;
}

/// What the phone knows right now that decides whether a link opens.
class LinkFacts {
  /// Creates the facts.
  const LinkFacts({required this.savedNumbers, required this.releasedScams});

  /// Before anything was read: no link opens.
  static const none = LinkFacts(savedNumbers: {}, releasedScams: null);

  /// Reads the facts from [scope]. What cannot be read opens no link.
  static Future<LinkFacts> read(LinkScope? scope) async {
    final savedNumbers = await readSavedNumbers(scope?.contacts);
    Set<String>? releasedScams;
    try {
      releasedScams = await scope?.released?.readScams() ?? const {};
    } on Object catch (e) {
      debugPrint('SafeSMS: reading the released messages failed: $e');
    }
    return LinkFacts(savedNumbers: savedNumbers, releasedScams: releasedScams);
  }

  /// The [senderKey] of every saved contact.
  final Set<String> savedNumbers;

  /// The keys of the messages that were hidden as a scam and then moved back
  /// to the inbox; null when that is not known.
  final Set<String>? releasedScams;

  /// Whether [message] may have been judged a scam when it arrived.
  bool _wasScam(Message message) {
    final scams = releasedScams;
    if (scams == null) return true;
    return scams.isNotEmpty &&
        scams.contains(
          ReleasedMessages.keyOf(
            message.address,
            message.timestamp,
            message.body,
          ),
        );
  }
}

/// Where a link opens.
enum LinkTarget {
  /// The phone's own browser: a contact or a trusted sender sent it.
  phoneBrowser,

  /// [MiniBrowserScreen], inside the app: the sender is unknown.
  miniBrowser,
}

/// The [senderKey] of every number that is saved in [contacts] right now.
///
/// The name shown for a sender is not enough to open a link: Android takes
/// two numbers for the same when only their ends are, so that a stranger
/// abroad could pass for a contact.
Future<Set<String>> readSavedNumbers(ContactsRepository? contacts) async {
  try {
    final all = await contacts?.search('') ?? const <Contact>[];
    return {
      for (final contact in all)
        if (isPhoneNumber(senderKey(contact.number))) senderKey(contact.number),
    };
  } on Object catch (e) {
    debugPrint('SafeSMS: reading the contacts for links failed: $e');
    return const {};
  }
}

/// Where the links of [message] open, or null when they stay closed: in a
/// message that links to a known scam website or was judged a scam, from a
/// sender the user blocked, and while the list of scam websites is not loaded.
///
/// With [inSpamFolder] the message is in the group of unknown senders, and its
/// links open only in the mini browser.
///
/// The check is on the phone. Nothing is sent anywhere.
LinkTarget? linkTargetOf(
  BuildContext context,
  Message message, {
  required LinkFacts facts,
  bool inSpamFolder = false,
}) {
  if (!message.isIncoming) return null;
  final scams = ScamWebsitesScope.maybeOf(context);
  if (scams == null || !scams.isLoaded || scams.isLinkedIn(message.body)) {
    return null;
  }
  if (inSpamFolder) return LinkTarget.miniBrowser;
  final sender = senderLevelOf(
    context,
    message.address,
    isContact: facts.savedNumbers.contains(senderKey(message.address)),
  );
  if (sender == TrustLevel.knownContact || sender == TrustLevel.trustedSender) {
    return LinkTarget.phoneBrowser;
  }
  final reports = ReportScope.maybeOf(context);
  if (reports?.isBlocked(message.address) ?? false) return null;
  return facts._wasScam(message) ? null : LinkTarget.miniBrowser;
}

/// The links of [message] that the user may open; see [linkTargetOf].
List<MessageLink> openableLinks(
  BuildContext context,
  Message message, {
  required LinkFacts facts,
  bool inSpamFolder = false,
}) =>
    linkTargetOf(context, message, facts: facts, inSpamFolder: inSpamFolder) ==
        null
    ? const []
    : readableLinks(message.body);

/// Where the links in [text] are and where they go. A link stays plain text
/// when it is not clear where it ends, and all of them do when the app cannot
/// read one, or when one has letters that can look like others.
List<MessageLink> readableLinks(String text) {
  try {
    if (hasUnreadableLink(text) || hasInternationalHostname(text)) {
      return const [];
    }
    // The names as a browser gets them: "%78n--" is "xn--" by now.
    final hosts = findLinkHosts(text);
    if (hosts.any(_lookAlike.hasMatch)) return const [];
    return [for (final word in _words.allMatches(text)) ?_linkOf(word, hosts)];
  } on FormatException {
    // Such as an endless port number. Must not stop the conversation.
    return const [];
  }
}

MessageLink? _linkOf(RegExpMatch word, List<String> hosts) {
  final before = _opening.stringMatch(word[0]!) ?? '';
  final shown = word[0]!.substring(before.length).replaceFirst(_closing, '');
  // A comma can be part of an address or stand between two, so what is on
  // either side of it could be another website than the sender meant.
  // Browsers do not agree on what a backslash means.
  if (_unclear.hasMatch(shown)) return null;
  final found = findLinkHosts(shown);
  if (found.length != 1 || !hosts.contains(found.single)) return null;
  final host = found.single;
  final hasScheme = _scheme.hasMatch(shown);
  // The word is the link and nothing else, like the "3.90/" before one.
  if (!hasScheme && !shown.toLowerCase().startsWith(host)) return null;
  final uri = Uri.parse(hasScheme ? shown : 'https://$shown');
  // "bank.example@evil.example" goes to evil.example. A number for an address
  // says nothing to the user, and can also be a version or a date.
  if (uri.host != host || uri.userInfo.isNotEmpty) return null;
  if (_numbers.hasMatch(host)) return null;
  final start = word.start + before.length;
  return MessageLink(start, start + shown.length, uri);
}

/// Shows the name of the website of [uri], a link in [message], and opens it
/// only after a yes. Everything is checked again after the yes: meanwhile a
/// new list of scam websites can arrive, or the contact be deleted.
Future<void> askToOpenLink(
  BuildContext context,
  Uri uri,
  Message message, {
  required LinkFacts facts,
  bool inSpamFolder = false,
}) async {
  final strings = Strings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final scope = LinkScope.maybeOf(context);
  LinkTarget? target(LinkFacts facts) =>
      linkTargetOf(context, message, facts: facts, inSpamFolder: inSpamFolder);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  final asked = target(facts);
  final explanation = [
    if (isSharedLinkHost(uri.host)) strings.openLinkUnknown,
    if (asked == LinkTarget.miniBrowser) strings.openLinkInside,
  ];
  final agreed = await askYesNo(
    context,
    question: strings.openLinkQuestion,
    website: uri.host,
    explanation: explanation.isEmpty ? null : explanation.join('\n\n'),
    yes: strings.openLinkConfirm,
  );
  if (!agreed) return;
  final now = await LinkFacts.read(scope);
  if (!context.mounted) return;
  final allowed = target(now);
  final isInMessage = readableLinks(message.body).any((l) => l.uri == uri);
  if (allowed == null || !isInMessage) {
    say(strings.openLinkStopped);
    return;
  }
  if (asked == LinkTarget.miniBrowser) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MiniBrowserScreen(uri: uri)),
    );
    return;
  }
  // The user said yes to the phone's browser, and the sender is no longer
  // someone they know.
  if (allowed != LinkTarget.phoneBrowser) {
    say(strings.openLinkStopped);
    return;
  }
  var opened = false;
  try {
    opened =
        await _channel.invokeMethod<bool>('open', {'url': '$uri'}) ?? false;
  } on Object catch (e) {
    // Without the link: it is part of a private message.
    debugPrint('SafeSMS: opening a link failed: ${e.runtimeType}');
  }
  if (!opened) say(strings.openLinkFailed);
}

final _words = RegExp(r'\S+');
const _marks = r'\u200e\u200f\u202a-\u202e\u2066-\u2069';
final _opening = RegExp('^[<"\'(\\[{$_marks]+');
final _closing = RegExp('[.!?:…,;،؛)\\]}>"\'$_marks]+\$');
final _unclear = RegExp('[<>"\'()\\[\\]{},;،؛\\\\$_marks]');
final _lookAlike = RegExp(r'(?:^|\.)xn--|[^a-z0-9.-]');
final _scheme = RegExp('^https?://', caseSensitive: false);
final _numbers = RegExp(r'^[0-9.]+$');
