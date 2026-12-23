import 'dart:convert';
import 'dart:io';

import 'link_finder.dart';
import 'sender_trust.dart';

/// The trusted senders and websites that come with the app.
class BundledWhitelist {
  /// Creates the list from [senders], websites trusted with all their
  /// subdomains ([domains]) and websites trusted alone ([hosts]).
  const BundledWhitelist({
    this.senders = const {},
    this.domains = const {},
    this.hosts = const {},
  });

  /// Reads the two bundled JSON files. Every entry needs a source. Invalid
  /// files throw [FormatException].
  factory BundledWhitelist.fromJson(String sendersJson, String websitesJson) {
    final senders = <String>{};
    for (final entry in _entries(sendersJson)) {
      senders.add(_text(entry, 'sender'));
    }
    final domains = <String>{};
    final hosts = <String>{};
    for (final entry in _entries(websitesJson)) {
      final subdomains = entry['subdomains'];
      if (subdomains is! bool) {
        throw FormatException('subdomains must be true or false: $entry');
      }
      (subdomains ? domains : hosts).add(_text(entry, 'host'));
    }
    return BundledWhitelist(senders: senders, domains: domains, hosts: hosts);
  }

  /// Asset with the trusted sender names.
  static const sendersAsset = 'lib/filter/data/trusted_senders.json';

  /// Asset with the trusted websites. It has every entry of
  /// `server/src/trusted_domains.mjs`; a test compares the two.
  static const websitesAsset = 'lib/filter/data/trusted_websites.json';

  /// Sender names, as they appear on an SMS.
  final Set<String> senders;

  /// Websites trusted with all their subdomains.
  final Set<String> domains;

  /// Websites trusted alone, without their subdomains.
  final Set<String> hosts;

  static Iterable<Map<String, dynamic>> _entries(String json) sync* {
    final entries = jsonDecode(json);
    if (entries is! List) throw const FormatException('Expected a JSON array');
    for (final entry in entries) {
      if (entry is! Map<String, dynamic>) {
        throw FormatException('Expected a JSON object: $entry');
      }
      _text(entry, 'owner');
      _text(entry, 'source');
      yield entry;
    }
  }

  static String _text(Map<String, dynamic> entry, String key) {
    final value = entry[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Missing $key: $entry');
    }
    return value;
  }
}

/// The senders and websites the user added.
class PersonalWhitelist {
  /// Creates the list.
  const PersonalWhitelist({this.senders = const [], this.websites = const []});

  /// Phone numbers and sender names, as the user added them.
  final List<String> senders;

  /// Websites from [websiteToTrust], trusted with their subdomains.
  final List<String> websites;
}

/// Everyone the user can rely on: the bundled list and their own additions.
///
/// Being on it never makes a scam link safe. Sender names can be faked, so
/// the filter's blocklist and rules come first.
class Whitelist {
  /// Joins [bundled] and [personal].
  Whitelist(this.bundled, this.personal)
    : _senders = SenderClassifier(
        trustedSenders: bundled.senders,
        personalWhitelist: personal.senders,
      );

  /// What comes with the app.
  final BundledWhitelist bundled;

  /// What the user added.
  final PersonalWhitelist personal;

  final SenderClassifier _senders;

  /// The trust level of [sender]; see [SenderClassifier.classify].
  SenderTrust trustOf(String sender, {required bool isContact}) =>
      _senders.classify(sender, isContact: isContact);

  /// Whether [host] is a trusted website.
  bool trustsWebsite(String host) =>
      bundled.hosts.contains(host) ||
      isBlockedHost(host, bundled.domains) ||
      isBlockedHost(host, personal.websites);

  /// Whether [text] has links, and all of them go to trusted websites. A link
  /// the app cannot read counts as not trusted.
  bool trustsLinksIn(String text) {
    final hosts = findLinkHosts(text);
    return hosts.isNotEmpty &&
        hosts.every(trustsWebsite) &&
        !hasUnreadableLink(text) &&
        !hasInternationalHostname(text);
  }
}

/// The website in [input] (`example.co.il` or a whole link), ready for the
/// personal list, or null when it cannot be trusted as one website: it is not
/// an address, there are several, or anyone can publish there, like
/// `co.il`, `bit.ly` or `github.io`.
String? websiteToTrust(String input) {
  final hosts = findLinkHosts(input.trim());
  if (hosts.length != 1) return null;
  final host = hosts.single.replaceFirst(RegExp(r'^www\.'), '');
  if (_ipAddress.hasMatch(host) || !host.contains('.')) return null;
  if (_sharedSuffix.hasMatch(host)) return null;
  return isSharedLinkHost(host) ? null : host;
}

/// Whether a website check says something about every link in [text]: there
/// are links, the app can read all of them, and none is on a link shortener or
/// on a platform where anyone can publish. Only such a message can be labelled
/// "Checked".
bool hasOnlyCheckableLinks(String text) {
  final hosts = findLinkHosts(text);
  return hosts.isNotEmpty &&
      !hasUnreadableLink(text) &&
      !hasInternationalHostname(text) &&
      !hosts.any(isSharedLinkHost);
}

/// Keeps the [PersonalWhitelist] in a small file inside the app's own
/// folder. Like the protection mode, it is read again for every use, because
/// the screens and the background engine run separately.
class PersonalWhitelistStore {
  /// Creates the store on [file].
  const PersonalWhitelistStore(this.file);

  /// File name inside the app's files folder.
  static const fileName = 'personal_whitelist.json';

  /// Where the list is kept.
  final File file;

  /// The user's list; empty when they added nothing or the file is damaged.
  /// Throws a [FileSystemException] when the phone cannot read the file.
  Future<PersonalWhitelist> read() async {
    if (!await file.exists()) return const PersonalWhitelist();
    final bytes = await file.readAsBytes();
    try {
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map<String, dynamic>) return const PersonalWhitelist();
      return PersonalWhitelist(
        senders: _strings(json['senders']),
        websites: _strings(json['websites']),
      );
    } on FormatException {
      return const PersonalWhitelist();
    }
  }

  /// Adds [sender]. False when it is blank; adding one twice changes nothing.
  Future<bool> addSender(String sender) async {
    final key = senderKey(sender);
    if (key.isEmpty) return false;
    await _update(
      (list) => PersonalWhitelist(
        senders: [
          ...list.senders.where((other) => senderKey(other) != key),
          sender.trim(),
        ],
        websites: list.websites,
      ),
    );
    return true;
  }

  /// Takes [sender] off the list, in any spelling.
  Future<void> removeSender(String sender) => _update(
    (list) => PersonalWhitelist(
      senders: [
        ...list.senders.where((other) => senderKey(other) != senderKey(sender)),
      ],
      websites: list.websites,
    ),
  );

  /// Adds the website in [input]. False when [websiteToTrust] refuses it.
  Future<bool> addWebsite(String input) async {
    final website = websiteToTrust(input);
    if (website == null) return false;
    await _update(
      (list) => PersonalWhitelist(
        senders: list.senders,
        websites: [
          ...list.websites.where((other) => other != website),
          website,
        ],
      ),
    );
    return true;
  }

  /// Takes [website] off the list.
  Future<void> removeWebsite(String website) => _update(
    (list) => PersonalWhitelist(
      senders: list.senders,
      websites: [...list.websites.where((other) => other != website)],
    ),
  );

  /// The last change of each file, finished or not, so that two changes at
  /// once do not lose one of them.
  static final _lastChanges = <String, Future<void>>{};

  Future<void> _update(PersonalWhitelist Function(PersonalWhitelist) change) {
    final previous = _lastChanges[file.path] ?? Future<void>.value();
    final update = previous.then((_) async {
      final list = change(await read());
      await file.parent.create(recursive: true);
      // The new file replaces the old one in one step.
      final draft = File('${file.path}.tmp');
      await draft.writeAsString(
        jsonEncode({'senders': list.senders, 'websites': list.websites}),
        flush: true,
      );
      await draft.rename(file.path);
    });
    // The caller gets the error of its own change; the next one still runs.
    _lastChanges[file.path] = update.then((_) {}, onError: (Object _) {});
    return update;
  }

  static List<String> _strings(Object? value) =>
      value is List ? [...value.whereType<String>()] : const [];
}

final _ipAddress = RegExp(r'^[0-9.]+$');

/// An ending that many unrelated websites share, like `co.il` or `org.uk`.
final _sharedSuffix = RegExp(
  r'^(?:ac|biz|co|com|edu|gen|go|gob|gov|gv|idf|info|k12|ltd|me|muni|ne|net|'
  r'nom|or|org|plc|sch)\.[a-z]{2}$',
);

/// Shared platforms cannot vouch for the particular page in a message.
bool isSharedLinkHost(String host) => isBlockedHost(host, _sharedPlatforms);

/// Link shorteners, and places where anyone can publish a page.
const _sharedPlatforms = {
  'bit.ly',
  'buff.ly',
  'cutt.ly',
  'did.li',
  'goo.gl',
  'is.gd',
  'lnkd.in',
  'ow.ly',
  'qr.ae',
  'rb.gy',
  'rebrand.ly',
  's.id',
  'shorturl.at',
  't.co',
  't.ly',
  't.me',
  'tiny.cc',
  'tinyurl.com',
  'v.gd',
  'wa.me',
  'amazonaws.com',
  'appspot.com',
  'azurewebsites.net',
  'blogspot.com',
  'carrd.co',
  'cloudfront.net',
  'dropbox.com',
  'duckdns.org',
  'facebook.com',
  'firebaseapp.com',
  'forms.gle',
  'framer.app',
  'github.io',
  'gitlab.io',
  'glitch.me',
  'google.com',
  'googleusercontent.com',
  'herokuapp.com',
  'instagram.com',
  'jotform.com',
  'linktr.ee',
  'myshopify.com',
  'netlify.app',
  'ngrok-free.app',
  'ngrok.io',
  'notion.site',
  'onrender.com',
  'pages.dev',
  'replit.app',
  'square.site',
  'strikingly.com',
  'surge.sh',
  'translate.goog',
  'trycloudflare.com',
  'typeform.com',
  'vercel.app',
  'web.app',
  'webflow.io',
  'weebly.com',
  'windows.net',
  'wixsite.com',
  'wordpress.com',
  'workers.dev',
};
