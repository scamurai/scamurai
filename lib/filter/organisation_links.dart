import 'dart:convert';

import 'link_finder.dart';

/// Finds messages that name a trusted organisation, such as a bank, but link
/// to a website that is not that organisation's.
///
/// Pure Dart and offline: parse the JSON once, then ask for each message.
class OrganisationLinks {
  OrganisationLinks._(this._organisations, this._trustedWebsites);

  /// How messages name each organisation of the trusted websites list.
  static const namesAsset = 'lib/filter/data/organisation_names.json';

  /// Reads the names, and each organisation's websites from the trusted
  /// websites list (`BundledWhitelist.websitesAsset`), joined by `owner`.
  /// Invalid files throw [FormatException].
  factory OrganisationLinks.fromJson(String namesJson, String websitesJson) {
    final websites = <String, Set<String>>{};
    for (final entry in _objects(websitesJson)) {
      (websites[_text(entry['owner'])] ??= {}).add(_text(entry['host']));
    }
    final organisations = <_Organisation>[];
    for (final entry in _objects(namesJson)) {
      final owner = _text(entry['owner']);
      final own = websites[owner];
      final names = _texts(entry['names']);
      if (own == null || names.isEmpty) {
        throw FormatException('No websites or no names: $owner');
      }
      organisations.add(
        _Organisation(_anyName(names), {
          ...own,
          ..._texts(entry['otherWebsites']),
        }),
      );
    }
    return OrganisationLinks._(organisations, {
      for (final hosts in websites.values) ...hosts,
    });
  }

  final List<_Organisation> _organisations;
  final Set<String> _trustedWebsites;

  /// Whether [text] names an organisation and one of its links goes to a
  /// website that is not that organisation's. A link the app cannot read, such
  /// as `https://пример.рф`, is never the organisation's.
  ///
  /// A link to another trusted organisation is not a mismatch: a health fund
  /// may write about the National Insurance Institute and link to itself.
  bool hasMismatch(String text) {
    final hosts = findLinkHosts(text);
    final unreadable = hasUnreadableUrl(text);
    if (hosts.isEmpty && !unreadable) return false;
    final words = _normalise(text.replaceAll(_addresses, ' '));
    final named = _organisations.where((o) => o.name.hasMatch(words)).toList();
    if (named.isEmpty) return false;
    if (unreadable) return true;
    final expected = {
      ..._trustedWebsites,
      for (final organisation in named) ...organisation.websites,
    };
    return hosts.any((host) => !isBlockedHost(host, expected));
  }
}

class _Organisation {
  const _Organisation(this.name, this.websites);

  /// Matches any of the names in a normalised text.
  final RegExp name;

  /// Its websites; their subdomains are its own too.
  final Set<String> websites;
}

/// Whole names only, so "מכבי תל אביב" or "לאומית" do not count. Hebrew and
/// Arabic attach short words like "from" and "the" to the front of a name.
RegExp _anyName(List<String> names) {
  const letter = r'0-9a-z\u05D0-\u05EA\u0620-\u064A';
  const attached =
      r'(?:[\u05D5\u05D4\u05D1\u05DC\u05DE\u05E9\u05DB]{1,3}-?|'
      r'[\u0648\u0641\u0628\u0644\u0643]?(?:\u0627\u0644)?)?';
  // The words of a name may also be joined by a hyphen: "בנק-לאומי".
  final any = names
      .map(
        (name) => _normalise(
          name,
        ).split(_wordBreak).map(RegExp.escape).join(r'[ \-\u05BE\u2013]+'),
      )
      .join('|');
  return RegExp('(?<![$letter])$attached(?:$any)(?![$letter])');
}

String _normalise(String text) => text
    .toLowerCase()
    .replaceAll(_invisibleCharacters, '')
    .replaceAll(_apostrophes, "'")
    .replaceAll(_whitespace, ' ');

final _invisibleCharacters = RegExp(
  r'[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]',
);
final _wordBreak = RegExp(r'[ \-]+');
final _apostrophes = RegExp(r'[\u05F3\u2019]');
final _whitespace = RegExp(r'\s+');

/// Links and email addresses: a name inside one does not name anybody.
final _addresses = RegExp(
  r'https?://\S+|[a-z0-9@._-]*[a-z0-9]\.[a-z]{2,}(?:[/?#]\S*)?',
  caseSensitive: false,
);

Iterable<Map<String, dynamic>> _objects(String json) sync* {
  final entries = jsonDecode(json);
  if (entries is! List) throw const FormatException('Expected a JSON array');
  for (final entry in entries) {
    if (entry is! Map<String, dynamic>) {
      throw FormatException('Expected a JSON object: $entry');
    }
    yield entry;
  }
}

String _text(Object? value) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Expected a text: $value');
  }
  return value;
}

List<String> _texts(Object? value) {
  if (value is! List) throw FormatException('Expected a list: $value');
  return [for (final item in value) _text(item)];
}
