import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../contacts/contacts_repository.dart';
import '../filter/link_finder.dart';
import '../filter/sender_trust.dart';
import '../filter/whitelist.dart';
import '../sms/message_repository.dart';
import 'format.dart';
import 'message_trust.dart';
import 'scam_link_warning.dart';
import 'strings.dart';
import 'trust_sender_bar.dart';
import 'widgets.dart';

/// Handled by `MainActivity`.
const _channel = MethodChannel('safesms/links');

/// Gives the conversation the phone's contacts, to check who sent a link.
class ContactsScope extends InheritedWidget {
  /// Provides [contacts] to [child].
  const ContactsScope({
    super.key,
    required this.contacts,
    required super.child,
  });

  /// The phone's contacts.
  final ContactsRepository contacts;

  /// The contacts, or null without a scope (tests of one screen).
  static ContactsRepository? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ContactsScope>()?.contacts;

  @override
  bool updateShouldNotify(ContactsScope old) => contacts != old.contacts;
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

/// The links of [message] that the user may open: none unless one of
/// [savedNumbers] or a trusted sender sent it, and none when it links to a
/// known scam website, when a link in it cannot be read, or while the list of
/// scam websites is not loaded.
///
/// The check is on the phone. Nothing is sent anywhere.
List<MessageLink> openableLinks(
  BuildContext context,
  Message message, {
  required Set<String> savedNumbers,
}) {
  if (!message.isIncoming) return const [];
  final sender = senderLevelOf(
    context,
    message.address,
    isContact: savedNumbers.contains(senderKey(message.address)),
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
  Message message,
) async {
  final strings = Strings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final contacts = ContactsScope.maybeOf(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  final agreed = await askYesNo(
    context,
    question: strings.openLinkQuestion,
    website: uri.host,
    explanation: isSharedLinkHost(uri.host) ? strings.openLinkUnknown : null,
    yes: strings.openLinkConfirm,
  );
  if (!agreed) return;
  final savedNumbers = await readSavedNumbers(contacts);
  if (!context.mounted) return;
  final links = openableLinks(context, message, savedNumbers: savedNumbers);
  if (!links.any((link) => link.uri == uri)) {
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
