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

  /// Whether a link in [text] goes to a listed website or its subdomain.
  bool isLinkedIn(String text) {
    final List<String> links;
    try {
      links = findLinkHosts(text);
    } on FormatException {
      // An address that cannot be read, such as one with an endless port
      // number. It must not stop the conversation from being shown.
      return false;
    }
    return links.any((host) => isBlockedHost(host, _hosts));
  }
}
