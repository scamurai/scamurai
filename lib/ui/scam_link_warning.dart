import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../filter/rules_sms_filter.dart';
import '../filter/scam_websites.dart';
import '../sms/message_repository.dart';
import 'message_trust.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// The known scam websites, for the screens. Tells them when the list is
/// loaded.
class ScamWebsitesController extends ChangeNotifier {
  /// Creates the controller. Call [load] once.
  ScamWebsitesController({AssetBundle? assets})
    : _assets = assets ?? rootBundle;

  final AssetBundle _assets;
  ScamWebsites? _websites;

  /// Reads the bundled list.
  Future<void> load() async {
    try {
      _websites = ScamWebsites.fromJson(
        await _assets.loadString(RulesSmsFilter.blocklistAsset),
      );
    } on Object catch (e) {
      debugPrint('SafeSMS: loading the scam websites failed: $e');
      return;
    }
    notifyListeners();
  }

  /// Whether the list is loaded. Until then no link can be checked.
  bool get isLoaded => _websites != null;

  /// Whether [text] links to a known scam website.
  bool isLinkedIn(String text) => _websites?.isLinkedIn(text) ?? false;

  /// Whether the website [host] is a known scam website.
  bool contains(String host) => _websites?.contains(host) ?? false;
}

/// Gives every screen under it the [ScamWebsitesController].
class ScamWebsitesScope extends InheritedNotifier<ScamWebsitesController> {
  /// Provides [controller] to [child]; null means there are no warnings.
  const ScamWebsitesScope({
    super.key,
    required ScamWebsitesController? controller,
    required super.child,
  }) : super(notifier: controller);

  /// The controller, or null when the app runs without one (tests). The
  /// calling widget rebuilds when the list is loaded.
  static ScamWebsitesController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScamWebsitesScope>()?.notifier;
}

/// The one trust label of [message] or, in its place, a warning when a saved
/// contact sent a link to a known scam website. That message is delivered
/// like every message of a contact, but the contact's phone may be hacked or
/// the number faked, so it must not look safe.
class MessageTrustLabel extends StatelessWidget {
  /// Creates the label of [message]. [contactName] is for a message that does
  /// not carry its contact's name. [fullWarning] shows the warning as a
  /// sentence that says what to do, for the conversation; otherwise it is as
  /// short as a label.
  const MessageTrustLabel(
    this.message, {
    super.key,
    this.contactName,
    this.fullWarning = false,
  });

  /// The delivered message.
  final Message message;

  /// Saved contact name, or null.
  final String? contactName;

  /// Whether the warning is a whole sentence.
  final bool fullWarning;

  /// Whether [message] gets the warning in place of its trust label.
  static bool isWarning(
    BuildContext context,
    Message message, {
    String? contactName,
  }) =>
      message.isIncoming &&
      trustLevelOf(context, message, contactName: contactName) ==
          TrustLevel.knownContact &&
      (ScamWebsitesScope.maybeOf(context)?.isLinkedIn(message.body) ?? false);

  @override
  Widget build(BuildContext context) {
    if (!isWarning(context, message, contactName: contactName)) {
      return TrustLabel(
        trustLevelOf(context, message, contactName: contactName),
      );
    }
    final strings = Strings.of(context);
    return fullWarning
        ? MessageBanner(
            message: strings.scamLinkWarning,
            tone: BannerTone.error,
          )
        : _ShortWarning(strings.scamLinkLabel);
  }
}

/// The warning in the place and size of a [TrustLabel].
class _ShortWarning extends StatelessWidget {
  const _ShortWarning(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.warning_amber, color: kErrorColor, size: 22),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            fontSize: kMinTextSize,
            fontWeight: FontWeight.bold,
            color: kErrorColor,
          ),
        ),
      ],
    ),
  );
}
