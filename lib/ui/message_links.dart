import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../filter/link_finder.dart';
import '../filter/whitelist.dart';
import '../sms/message_repository.dart';
import 'message_trust.dart';
import 'scam_link_warning.dart';
import 'strings.dart';
import 'trust_sender_bar.dart';
import 'widgets.dart';

/// Handled by `MainActivity`.
const _channel = MethodChannel('safesms/links');

/// The links of [message] that the user may open: none unless a saved contact
/// or a trusted sender sent it, and none when it links to a known scam
/// website, when a link in it cannot be read, or while the list of scam
/// websites is not loaded.
///
/// The check is on the phone. Nothing is sent anywhere.
List<MessageLink> openableLinks(
  BuildContext context,
  Message message, {
  String? contactName,
}) {
  if (!message.isIncoming) return const [];
  final sender = senderLevelOf(
    context,
    message.address,
    isContact: (message.contactName ?? contactName) != null,
  );
  if (sender != TrustLevel.knownContact && sender != TrustLevel.trustedSender) {
    return const [];
  }
  final scams = ScamWebsitesScope.maybeOf(context);
  if (scams == null || !scams.isLoaded || scams.isLinkedIn(message.body)) {
    return const [];
  }
  return readableLinks(message.body);
}

/// Where the links in [text] are and where they go, or nothing at all when
/// the app is not sure about every one of them.
List<MessageLink> readableLinks(String text) {
  try {
    if (hasUnreadableLink(text) || hasInternationalHostname(text)) {
      return const [];
    }
    final hosts = findLinkHosts(text);
    return [for (final word in _words.allMatches(text)) ?_linkOf(word, hosts)];
  } on FormatException {
    // Such as an endless port number. Must not stop the conversation.
    return const [];
  }
}

MessageLink? _linkOf(RegExpMatch word, List<String> hosts) {
  final shown = word[0]!.replaceFirst(_endOfSentence, '');
  // Browsers do not agree on what a backslash in an address means.
  if (shown.contains(r'\')) return null;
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
  return MessageLink(word.start, word.start + shown.length, uri);
}

/// Shows the name of the website of [uri] and opens it only after a yes.
Future<void> askToOpenLink(BuildContext context, Uri uri) async {
  final strings = Strings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final agreed = await askYesNo(
    context,
    question: strings.openLinkQuestion,
    website: uri.host,
    explanation: isSharedLinkHost(uri.host) ? strings.openLinkUnknown : null,
    yes: strings.openLinkConfirm,
  );
  if (!agreed) return;
  var opened = false;
  try {
    opened =
        await _channel.invokeMethod<bool>('open', {'url': '$uri'}) ?? false;
  } on Object catch (e) {
    // Without the link: it is part of a private message.
    debugPrint('SafeSMS: opening a link failed: ${e.runtimeType}');
  }
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(strings.openLinkFailed)));
  }
}

/// The same characters that end a link for [findLinks].
final _words = RegExp(
  r'''[^\s<>"'()[\]{},;،\u200e\u200f\u202a-\u202e\u2066-\u2069]+''',
);
final _endOfSentence = RegExp(r'[.!?:…]+$');
final _scheme = RegExp('^https?://', caseSensitive: false);
final _numbers = RegExp(r'^[0-9.]+$');
