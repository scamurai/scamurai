import 'dart:convert';

import 'link_finder.dart';
import 'organisation_links.dart';
import 'sms_filter.dart';

/// The kind of a confirmed scam, in words that say nothing about the message
/// itself: the guardian's alert names it.
enum ScamKind {
  /// It links to a known scam website.
  website,

  /// A payment for a parcel.
  parcel,

  /// "Verify your account".
  account,

  /// "Update your card".
  payment,

  /// A prize that costs money.
  prize,

  /// A tax refund.
  tax,
}

/// Offline Sprint 0 filter. Parse bundled JSON once before receiving messages;
/// [decide] then needs no file access, Flutter APIs, or network calls.
class RulesSmsFilter implements SmsFilter {
  RulesSmsFilter._(
    this._rules,
    this._blockedDomains,
    this._organisations, [
    this._historical = false,
  ]);

  /// Bundled rule definitions, shared by the app and the evaluation command.
  static const rulesAsset = 'lib/filter/data/rules.json';

  /// Reviewed scam hosts and the reserved demo host for offline checks.
  static const blocklistAsset = 'lib/filter/data/blocked_domains.json';

  /// Builds a filter from the two bundled JSON arrays. With [organisations],
  /// a link that does not belong to the organisation a message names is
  /// suspicious.
  /// Invalid definitions throw [FormatException] during startup.
  factory RulesSmsFilter.fromJson(
    String rulesJson,
    String blocklistJson, {
    OrganisationLinks? organisations,
  }) {
    final definitions = jsonDecode(rulesJson);
    final domains = jsonDecode(blocklistJson);
    if (definitions is! List || domains is! List) {
      throw const FormatException('Rules and blocklist must be JSON arrays');
    }
    final ids = <String>{};
    final rules = <_Rule>[];
    for (final definition in definitions) {
      final rule = _Rule.fromJson(definition);
      if (!ids.add(rule.id)) {
        throw FormatException('Duplicate rule id: ${rule.id}');
      }
      rules.add(rule);
    }
    final blockedDomains = <String>{};
    for (final domain in domains) {
      if (domain is! String ||
          !_domainPattern.hasMatch(domain) ||
          domain.contains('..')) {
        throw FormatException('Expected a bare domain: $domain');
      }
      blockedDomains.add(domain.toLowerCase());
    }
    return RulesSmsFilter._(rules, blockedDomains, organisations);
  }

  final List<_Rule> _rules;
  final Set<String> _blockedDomains;
  final OrganisationLinks? _organisations;
  final bool _historical;

  /// Keep organisation checks and the rules for international hostnames and
  /// for a website after an `@` out of historical cleanup. Messages hidden at
  /// setup expire after 30 days.
  RulesSmsFilter get withoutOrganisations =>
      RulesSmsFilter._(_rules, _blockedDomains, null, true);

  @override
  Verdict decide(Sms sms) {
    // This precedence is the agreed Sprint 0 requirement, including bad links.
    if (sms.isContact) return Verdict.safe;

    final hosts = findLinkHosts(sms.body);
    if (hosts.any((host) => isBlockedHost(host, _blockedDomains))) {
      return Verdict.malicious;
    }

    final text = _normalize(sms.body);
    final hiddenLink =
        hasInternationalHostname(sms.body) || hasWebsiteAfterAt(sms.body);
    var verdict = !_historical && hiddenLink
        ? Verdict.suspicious
        : Verdict.safe;
    for (final rule in _rules) {
      if (rule.matches(text, hasLink: hosts.isNotEmpty)) {
        if (rule.verdict == Verdict.malicious) return Verdict.malicious;
        verdict = Verdict.suspicious;
      }
    }
    if (verdict == Verdict.safe &&
        (_organisations?.hasMismatch(sms.body) ?? false)) {
      return Verdict.suspicious;
    }
    return verdict;
  }

  /// The kind of scam [sms] is, or null when [decide] does not call it
  /// malicious. What the text says comes before "a known scam website", which
  /// tells less.
  ScamKind? kindOf(Sms sms) {
    if (decide(sms) != Verdict.malicious) return null;
    final hasLink = findLinkHosts(sms.body).isNotEmpty;
    final text = _normalize(sms.body);
    for (final rule in _rules) {
      if (rule.verdict == Verdict.malicious &&
          rule.matches(text, hasLink: hasLink)) {
        return rule.kind;
      }
    }
    return ScamKind.website;
  }
}

final _domainPattern = RegExp(
  r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?'
  r'(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?)+$',
);
final _invisibleCharacters = RegExp(
  r'[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]',
);
final _whitespace = RegExp(r'\s+');

String _normalize(String text) => text
    .toLowerCase()
    .replaceAll(_invisibleCharacters, '')
    .replaceAll(_whitespace, ' ')
    .trim();

class _Rule {
  _Rule(this.id, this.verdict, this.requiresLink, this.groups);

  factory _Rule.fromJson(Object? definition) {
    if (definition is! Map<String, dynamic>) {
      throw const FormatException('Every rule must be a JSON object');
    }
    final id = definition['id'];
    final verdict = definition['verdict'];
    final requiresLink = definition['requiresLink'];
    final allOf = definition['allOf'];
    if (id is! String ||
        id.trim().isEmpty ||
        (verdict != 'suspicious' && verdict != 'malicious') ||
        requiresLink is! bool ||
        allOf is! List ||
        allOf.isEmpty) {
      throw const FormatException(
        'Rule needs id, verdict, requiresLink, allOf',
      );
    }
    final groups = <List<String>>[];
    for (final group in allOf) {
      if (group is! List || group.isEmpty) {
        throw FormatException('$id: every allOf group needs phrases');
      }
      final phrases = <String>[];
      for (final phrase in group) {
        if (phrase is! String || _normalize(phrase).isEmpty) {
          throw FormatException('$id: phrases must be nonempty strings');
        }
        phrases.add(_normalize(phrase));
      }
      groups.add(phrases);
    }
    return _Rule(
      id,
      verdict == 'malicious' ? Verdict.malicious : Verdict.suspicious,
      requiresLink,
      groups,
    );
  }

  final String id;
  final Verdict verdict;
  final bool requiresLink;
  final List<List<String>> groups;

  /// Whether the normalized [text] has a phrase of every group.
  bool matches(String text, {required bool hasLink}) =>
      (hasLink || !requiresLink) &&
      groups.every((group) => group.any(text.contains));

  /// From the id, which is a language and a topic: `he-parcel-fee`.
  ScamKind get kind => switch (id.substring(id.indexOf('-') + 1)) {
    'parcel-fee' => ScamKind.parcel,
    'account-verification' => ScamKind.account,
    'payment-update' => ScamKind.payment,
    'prize-fee' => ScamKind.prize,
    'tax-refund' => ScamKind.tax,
    // Every rule needs a link, so this is true of one without a kind.
    _ => ScamKind.website,
  };
}
