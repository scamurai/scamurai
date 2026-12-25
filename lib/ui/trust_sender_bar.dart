import 'package:flutter/material.dart';

import '../filter/sender_trust.dart';
import 'strings.dart';
import 'whitelist_scope.dart';
import 'widgets.dart';

/// The "Trust this sender" button of a conversation, or a line saying that
/// the user already does. Shows nothing for contacts and for senders the app
/// trusts by itself.
class TrustSenderBar extends StatelessWidget {
  /// Creates the bar for the conversation with [address].
  const TrustSenderBar({
    super.key,
    required this.address,
    required this.isContact,
  });

  /// The other side's phone number or sender name.
  final String address;

  /// Whether [address] is a saved contact.
  final bool isContact;

  /// Whether the bar for [address] has its button. Without it, the name at
  /// the top of the conversation already says that the sender is trusted.
  static bool canTrust(
    BuildContext context,
    String address, {
    required bool isContact,
  }) => _trustOf(context, address, isContact) == SenderTrust.unknown;

  static SenderTrust? _trustOf(
    BuildContext context,
    String address,
    bool isContact,
  ) => WhitelistScope.maybeOf(
    context,
  )?.whitelist?.trustOf(address, isContact: isContact);

  @override
  Widget build(BuildContext context) {
    final controller = WhitelistScope.maybeOf(context);
    final trust = _trustOf(context, address, isContact);
    final strings = Strings.of(context);
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
    return switch (trust) {
      SenderTrust.unknown => Padding(
        padding: padding,
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            icon: const Icon(Icons.verified_user),
            label: Text(strings.trustSender),
            onPressed: () => _ask(context, controller!),
          ),
        ),
      ),
      SenderTrust.personalWhitelist => Padding(
        padding: padding,
        child: Text(strings.trustedByYou, textAlign: TextAlign.center),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Future<void> _ask(
    BuildContext context,
    WhitelistController controller,
  ) async {
    final strings = Strings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await askYesNo(
      context,
      question: strings.trustQuestion,
      explanation: strings.trustExplanation,
      yes: strings.trustConfirm,
    );
    if (!agreed) return;
    try {
      await controller.addSender(address);
    } on Object catch (e) {
      debugPrint('SafeSMS: trusting a sender failed: $e');
      messenger.showSnackBar(SnackBar(content: Text(strings.trustSaveFailed)));
    }
  }
}

/// Asks [question] and returns whether the user tapped [yes]. Tapping
/// "cancel" or beside the question is a no. [website] is shown whole, in large
/// text, above [explanation].
Future<bool> askYesNo(
  BuildContext context, {
  required String question,
  String? website,
  String? explanation,
  required String yes,
}) async {
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(question),
      content: website == null && explanation == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (website != null) WebsiteName(website),
                if (website != null && explanation != null)
                  const SizedBox(height: 12),
                if (explanation != null) Text(explanation),
              ],
            ),
      scrollable: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(Strings.of(context).cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return agreed ?? false;
}
