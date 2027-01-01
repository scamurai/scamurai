import 'dart:convert';

import 'link_finder.dart';

/// The bundled list of known scam websites, for warning about a message that
/// is delivered although it links to one: a saved contact's message is never
/// hidden (see `RulesSmsFilter`).
///
/// Pure Dart and offline: parse the JSON once, then ask for each message.
class ScamWebsites {
  const ScamWebsites._(this._hosts);

  /// Reads the JSON array of `RulesSmsFilter.blocklistAsset`. Anything else
  /// throws [FormatException].
  factory ScamWebsites.fromJson(String json) {
    final hosts = jsonDecode(json);
    if (hosts is! List || hosts.any((host) => host is! String)) {
      throw const FormatException('Expected a JSON array of websites');
    }
    return ScamWebsites._({...hosts.cast<String>()});
  }

  final Set<String> _hosts;

  /// Whether the website [host] is listed, or is a subdomain of one.
  bool contains(String host) => isBlockedHost(host, _hosts);

  /// Whether a link in [text] goes to a listed website or its subdomain.
  bool isLinkedIn(String text) {
    final List<String> links;
    try {
      links = findLinkHosts(text.replaceAll(_endlessPort, ':0'));
    } on FormatException {
      // Must not stop the conversation from being shown.
      return false;
    }
    return links.any((host) => isBlockedHost(host, _hosts));
  }
}

/// A port number too long to be real. Dart fails to read it, and then every
/// link of the message is lost. The port says nothing about the website, so a
/// short number takes its place and the links stay apart as they were.
final _endlessPort = RegExp(r':[0-9]{6,}');
