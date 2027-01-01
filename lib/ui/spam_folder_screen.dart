import 'package:flutter/material.dart';

import '../sms/hidden_messages.dart';
import '../sms/hidden_store.dart';
import '../sms/message_repository.dart';
import 'ask_guardian.dart';
import 'format.dart';
import 'message_links.dart';
import 'pin_gate.dart';
import 'report_button.dart';
import 'strings.dart';
import 'theme.dart';
import 'trust_sender_bar.dart';
import 'widgets.dart';

/// The spam folder: every hidden message, in two groups. Unknown senders open
/// at once; the messages blocked as scam open with the PIN.
class SpamFolderScreen extends StatelessWidget {
  /// Creates the screen on [messages].
  const SpamFolderScreen({super.key, required this.messages});

  /// Where the hidden messages come from.
  final HiddenMessages messages;

  /// Whether the folder can be opened from [context]: it needs the hidden
  /// messages and a PIN, which sample data does not have.
  static bool isAvailable(BuildContext context) =>
      HiddenMessagesScope.maybeOf(context) != null &&
      PinScope.maybeOf(context) != null;

  Future<void> _open(BuildContext context, HiddenGroup group) async {
    final strings = Strings.of(context);
    final pinStore = PinScope.maybeOf(context);
    final locked = group == HiddenGroup.blockedAsScam;
    // Never show a possible scam because the PIN is missing.
    if (locked && pinStore == null) return;
    final title = locked ? strings.blockedAsScam : strings.unknownSenders;
    // The list reads the messages itself when it opens, so a blocked message
    // is read only after the PIN, and one that just arrived is there too.
    final list = _HiddenListScreen(
      title: title,
      group: group,
      messages: messages,
    );
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => locked
            ? PinGate(store: pinStore!, title: title, child: list)
            : list,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return _TitledPage(
      title: strings.spamFolder,
      child: _HiddenLoader(
        messages: messages,
        builder: (context, all, reload) {
          int count(HiddenGroup group) =>
              all.where((sms) => HiddenGroup.of(sms.verdict) == group).length;
          List<Widget> about(String note, HiddenGroup group) => [
            Text(note),
            Text(
              strings.hiddenCount(count(group)),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ];
          Future<void> open(HiddenGroup group) async {
            await _open(context, group);
            // A message may have been hidden in the meantime.
            await reload();
          }

          return ListView(
            children: [
              NavigationRow(
                icon: Icons.person_off,
                title: strings.unknownSenders,
                lines: about(
                  strings.unknownSendersNote,
                  HiddenGroup.unknownSenders,
                ),
                onTap: () => open(HiddenGroup.unknownSenders),
              ),
              const Divider(height: 1),
              NavigationRow(
                icon: Icons.lock,
                title: strings.blockedAsScam,
                lines: about(
                  strings.blockedAsScamNote,
                  HiddenGroup.blockedAsScam,
                ),
                onTap: () => open(HiddenGroup.blockedAsScam),
              ),
              const Divider(height: 1),
            ],
          );
        },
      ),
    );
  }
}

/// Reads the hidden messages when it opens and shows them with [builder],
/// or says that it failed and offers to try again.
class _HiddenLoader extends StatefulWidget {
  const _HiddenLoader({required this.messages, required this.builder});

  final HiddenMessages messages;
  final Widget Function(
    BuildContext context,
    List<BlockedSms> all,
    Future<void> Function() reload,
  )
  builder;

  @override
  State<_HiddenLoader> createState() => _HiddenLoaderState();
}

class _HiddenLoaderState extends State<_HiddenLoader> {
  List<BlockedSms>? _all;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final all = await widget.messages.all();
      if (!mounted) return;
      setState(() {
        _all = all;
        _failed = false;
      });
    } on Object catch (e) {
      debugPrint('SafeSMS: reading the spam folder failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() => _failed = false);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      final strings = Strings.of(context);
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          MessageBanner(
            message: strings.spamFolderFailed,
            tone: BannerTone.error,
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _retry, child: Text(strings.tryAgain)),
        ],
      );
    }
    final all = _all;
    if (all == null) return const LoadingIndicator();
    return widget.builder(context, all, _load);
  }
}

/// A screen of the folder: a large title with a back button over [child].
class _TitledPage extends StatelessWidget {
  const _TitledPage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          LargeTitleHeader(title: title, showBack: true),
          Expanded(child: child),
        ],
      ),
    ),
  );
}

/// The messages of one group, newest first. Tapping one shows all of it.
class _HiddenListScreen extends StatelessWidget {
  const _HiddenListScreen({
    required this.title,
    required this.group,
    required this.messages,
  });

  final String title;
  final HiddenGroup group;
  final HiddenMessages messages;

  @override
  Widget build(BuildContext context) => _TitledPage(
    title: title,
    child: _HiddenLoader(
      messages: messages,
      builder: (context, all, reload) {
        final shown = [
          for (final sms in all)
            if (HiddenGroup.of(sms.verdict) == group) sms,
        ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
        if (shown.isEmpty) {
          return EmptyState(
            icon: Icons.inbox_outlined,
            message: Strings.of(context).noHiddenMessages,
          );
        }
        return ListView.builder(
          itemCount: shown.length,
          itemBuilder: (context, index) => _HiddenRow(
            shown[index],
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _HiddenMessageScreen(
                    sms: shown[index],
                    messages: messages,
                  ),
                ),
              );
              // It may have been released.
              await reload();
            },
          ),
        );
      },
    ),
  );
}

/// The text of a hidden message; a picture message may have none.
String _textOf(BlockedSms sms, Strings strings) =>
    sms.body.isEmpty && sms.hasFiles ? strings.picture : sms.body;

class _HiddenRow extends StatelessWidget {
  const _HiddenRow(this.sms, {required this.onTap});

  final BlockedSms sms;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PersonRow(
    avatar: const ContactAvatar(contactName: null),
    title: SenderName(address: sms.sender, contactName: null),
    trailing: Text(
      formatMessageTime(
        sms.timestamp,
        yesterday: Strings.of(context).yesterday,
      ),
      style: const TextStyle(fontSize: kMinTextSize, color: kQuietTextColor),
    ),
    lines: [
      const SizedBox(height: 2),
      Text(
        _textOf(sms, Strings.of(context)),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: kBodyTextSize, color: kQuietTextColor),
      ),
    ],
    onTap: onTap,
  );
}

/// One hidden message in full, without a reply box. A link of an unknown
/// sender opens in the mini browser; in a message blocked as scam the text is
/// plain. Under it, the user can ask the guardian, move it back to the inbox,
/// report it and trust its sender.
class _HiddenMessageScreen extends StatefulWidget {
  const _HiddenMessageScreen({required this.sms, required this.messages});

  final BlockedSms sms;
  final HiddenMessages messages;

  @override
  State<_HiddenMessageScreen> createState() => _HiddenMessageScreenState();
}

class _HiddenMessageScreenState extends State<_HiddenMessageScreen> {
  bool _releasing = false;

  Future<void> _release() async {
    final sms = widget.sms;
    final strings = Strings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (HiddenGroup.of(sms.verdict) == HiddenGroup.blockedAsScam) {
      final agreed = await askYesNo(
        context,
        question: strings.releaseQuestion,
        explanation: strings.releaseWarning,
        yes: strings.releaseConfirm,
      );
      if (!agreed || !mounted) return;
    }
    setState(() => _releasing = true);
    try {
      await widget.messages.release(sms);
    } on Object catch (e) {
      debugPrint('SafeSMS: releasing a message failed: $e');
      messenger.showSnackBar(SnackBar(content: Text(strings.releaseFailed)));
      if (mounted) setState(() => _releasing = false);
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(strings.releaseDone)));
    if (route == null || !route.isActive) return;
    // Its own screen and not the top one: that is the PIN, if the user left
    // the app meanwhile.
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sms = widget.sms;
    final message = Message(
      id: 'hidden',
      address: sms.sender,
      body: _textOf(sms, Strings.of(context)),
      timestamp: sms.timestamp,
      isIncoming: true,
    );
    final canOpenLinks =
        HiddenGroup.of(sms.verdict) == HiddenGroup.unknownSenders;
    return _TitledPage(
      // Isolated, so a "+" stays before the number in a right-to-left title.
      title: isPhoneNumber(sms.sender)
          ? '\u2066${sms.sender}\u2069'
          : sms.sender,
      child: ListView(
        children: [
          MessageBubble(
            message: message,
            links: canOpenLinks
                ? openableLinks(
                    context,
                    message,
                    facts: LinkFacts.none,
                    inSpamFolder: true,
                  )
                : const [],
            onOpenLink: (uri) => askToOpenLink(
              context,
              uri,
              message,
              facts: LinkFacts.none,
              inSpamFolder: true,
            ),
          ),
          if (sms.hasFiles)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: MessageBanner(message: Strings.of(context).hiddenPicture),
            ),
          AskGuardian(body: sms.body),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: FilledButton.icon(
              icon: const Icon(Icons.move_to_inbox),
              label: Text(Strings.of(context).releaseMessage),
              onPressed: _releasing ? null : _release,
            ),
          ),
          Center(
            child: ReportButton(sender: sms.sender, body: sms.body),
          ),
          BlockedSenderBar(
            address: sms.sender,
            child: TrustSenderBar(address: sms.sender, isContact: false),
          ),
        ],
      ),
    );
  }
}

/// The row in the inbox that opens the spam folder. A row with words: a third
/// round button does not fit on a small phone.
class SpamFolderRow extends StatelessWidget {
  /// Creates the row. Show it only when [SpamFolderScreen.isAvailable].
  const SpamFolderRow({super.key});

  @override
  Widget build(BuildContext context) => NavigationRow(
    icon: Icons.report_outlined,
    title: Strings.of(context).spamFolder,
    compact: true,
    onTap: () {
      final messages = HiddenMessagesScope.maybeOf(context)!;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SpamFolderScreen(messages: messages),
        ),
      );
    },
  );
}

/// Gives every screen the app's [HiddenMessages].
class HiddenMessagesScope extends InheritedWidget {
  /// Provides [messages] to [child].
  const HiddenMessagesScope({
    super.key,
    required this.messages,
    required super.child,
  });

  /// The hidden messages, or null when the app runs without them.
  final HiddenMessages? messages;

  /// The hidden messages for [context], or null.
  static HiddenMessages? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<HiddenMessagesScope>()
      ?.messages;

  @override
  bool updateShouldNotify(HiddenMessagesScope old) => old.messages != messages;
}
