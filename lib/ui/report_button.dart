import 'package:flutter/material.dart';

import '../filter/sender_trust.dart';
import '../sms/blocked_senders.dart';
import '../sms/website_report.dart';
import 'strings.dart';
import 'trust_sender_bar.dart' show askYesNo;

/// Reports websites and blocks senders for the screens. Tells them when the
/// blocked senders change.
class ReportController extends ChangeNotifier {
  /// Creates the controller.
  ReportController(this._reporter, this._store);

  final WebsiteReporter _reporter;
  final BlockedSendersStore _store;
  late Set<String> _blocked = _read();

  Set<String> _read() {
    try {
      return _store.read();
    } on Object catch (e) {
      debugPrint('SafeSMS: reading the blocked senders failed: $e');
      return {};
    }
  }

  /// Whether the user blocked [sender].
  bool isBlocked(String sender) => _blocked.contains(senderKey(sender));

  /// Sends the names of [websites]; see [WebsiteReporter.send].
  Future<void> report(List<String> websites) => _reporter.send(websites);

  /// Blocks [sender] on this phone. Throws when it cannot be saved.
  void block(String sender) => _change(() => _store.block(sender));

  /// Stops blocking [sender]. Throws when it cannot be saved.
  void unblock(String sender) => _change(() => _store.unblock(sender));

  void _change(void Function() change) {
    change();
    _blocked = _read();
    notifyListeners();
  }
}

/// Gives every screen under it the [ReportController].
class ReportScope extends InheritedNotifier<ReportController> {
  /// Provides [controller] to [child].
  const ReportScope({
    super.key,
    required ReportController? controller,
    required super.child,
  }) : super(notifier: controller);

  /// The controller, or null when the app runs without one (sample data).
  static ReportController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReportScope>()?.notifier;
}

/// The "Report" button of one received message. After a question it sends
/// the names of the websites in it, or, when there are none, blocks the
/// sender on this phone and sends nothing.
///
/// Shows nothing when there is nothing left to do: no website, and the
/// sender is already blocked.
class ReportButton extends StatefulWidget {
  /// Creates the button for the message [body] from [sender].
  const ReportButton({super.key, required this.sender, required this.body});

  /// Phone number or sender name.
  final String sender;

  /// The text of the message.
  final String body;

  @override
  State<ReportButton> createState() => _ReportButtonState();
}

class _ReportButtonState extends State<ReportButton> {
  bool _sending = false;

  Future<void> _report(ReportController controller, List<String> sites) async {
    final strings = Strings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final block = sites.isEmpty;
    final agreed = await askYesNo(
      context,
      question: block ? strings.blockQuestion : strings.reportQuestion,
      explanation: block
          ? strings.blockExplanation
          // Each name isolated, so it reads left to right.
          : [
              strings.reportExplanation,
              for (final site in sites) '\u2066$site\u2069',
              strings.reportStaysHere,
            ].join('\n'),
      yes: block ? strings.blockConfirm : strings.reportConfirm,
    );
    if (!agreed) return;
    if (mounted) setState(() => _sending = true);
    String result;
    try {
      if (block) {
        controller.block(widget.sender);
        result = strings.blockDone;
      } else {
        await controller.report(sites);
        result = strings.reportDone;
      }
    } on Object catch (e) {
      debugPrint('SafeSMS: a report failed: $e');
      result = block ? strings.blockFailed : strings.reportFailed;
    }
    messenger.showSnackBar(SnackBar(content: Text(result)));
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final controller = ReportScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    final sites = reportableWebsites(widget.body);
    if (sites.isEmpty && controller.isBlocked(widget.sender)) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      icon: const Icon(Icons.flag_outlined),
      label: Text(Strings.of(context).reportMessage),
      onPressed: _sending ? null : () => _report(controller, sites),
    );
  }
}

/// Says that the user blocked [address], with a button that undoes it. Shows
/// [child] for everyone else.
class BlockedSenderBar extends StatelessWidget {
  /// Creates the bar for [address].
  const BlockedSenderBar({
    super.key,
    required this.address,
    required this.child,
  });

  /// Phone number or sender name.
  final String address;

  /// Shown when [address] is not blocked.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = ReportScope.maybeOf(context);
    if (controller == null || !controller.isBlocked(address)) return child;
    final strings = Strings.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(strings.senderBlocked, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              try {
                controller.unblock(address);
              } on Object catch (e) {
                debugPrint('SafeSMS: unblocking a sender failed: $e');
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(strings.blockFailed)));
              }
            },
            child: Text(strings.unblockSender),
          ),
        ],
      ),
    );
  }
}
