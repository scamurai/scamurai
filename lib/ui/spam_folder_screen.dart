import 'package:flutter/material.dart';

import '../sms/hidden_messages.dart';
import '../sms/hidden_store.dart';
import '../sms/message_repository.dart';
import 'format.dart';
import 'pin_gate.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// The spam folder: every hidden message, in two groups. Unknown senders open
/// at once; the messages blocked as scam open with the PIN.
class SpamFolderScreen extends StatefulWidget {
  /// Creates the screen on [messages].
  const SpamFolderScreen({super.key, required this.messages});

  /// Where the hidden messages come from.
  final HiddenMessages messages;

  /// Whether the folder can be opened from [context]: it needs the hidden
  /// messages and a PIN, which sample data does not have.
  static bool isAvailable(BuildContext context) =>
      HiddenMessagesScope.maybeOf(context) != null &&
      PinScope.maybeOf(context) != null;

  @override
  State<SpamFolderScreen> createState() => _SpamFolderScreenState();
}

class _SpamFolderScreenState extends State<SpamFolderScreen> {
  List<BlockedSms>? _messages;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final messages = await widget.messages.all();
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _failed = false;
      });
    } on Object catch (e) {
      debugPrint('SafeSMS: opening the spam folder failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() => _failed = false);
    _load();
  }

  Future<void> _open(HiddenGroup group, List<BlockedSms> messages) async {
    final strings = Strings.of(context);
    final pinStore = PinScope.maybeOf(context);
    final locked = group == HiddenGroup.blockedAsScam;
    // Never show a possible scam because the PIN is missing.
    if (locked && pinStore == null) return;
    final title = locked ? strings.blockedAsScam : strings.unknownSenders;
    final list = _HiddenListScreen(title: title, messages: messages);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => locked
            ? PinGate(store: pinStore!, title: title, child: list)
            : list,
      ),
    );
    // A message may have been hidden in the meantime.
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return _TitledPage(title: strings.spamFolder, child: _body(strings));
  }

  Widget _body(Strings strings) {
    if (_failed) {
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
    final messages = _messages;
    if (messages == null) return const LoadingIndicator();
    List<BlockedSms> of(HiddenGroup group) => [
      for (final sms in messages)
        if (HiddenGroup.of(sms.verdict) == group) sms,
    ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final unknown = of(HiddenGroup.unknownSenders);
    final blocked = of(HiddenGroup.blockedAsScam);
    return ListView(
      children: [
        _GroupRow(
          icon: Icons.person_off,
          title: strings.unknownSenders,
          note: strings.unknownSendersNote,
          count: unknown.length,
          onTap: () => _open(HiddenGroup.unknownSenders, unknown),
        ),
        const Divider(height: 1),
        _GroupRow(
          icon: Icons.lock,
          title: strings.blockedAsScam,
          note: strings.blockedAsScamNote,
          count: blocked.length,
          onTap: () => _open(HiddenGroup.blockedAsScam, blocked),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

/// One large row that opens a group.
class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.icon,
    required this.title,
    required this.note,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String note;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return TappableRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(icon, size: kFieldIconSize, color: kPrimaryColor),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  const SizedBox(height: 4),
                  Text(note),
                  const SizedBox(height: 4),
                  Text(
                    Strings.of(context).hiddenCount(count),
                    style: text.titleSmall,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: kFieldIconSize,
              color: kQuietTextColor,
            ),
          ],
        ),
      ),
    );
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
  const _HiddenListScreen({required this.title, required this.messages});

  final String title;
  final List<BlockedSms> messages;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return _TitledPage(
      title: title,
      child: messages.isEmpty
          ? EmptyState(
              icon: Icons.inbox_outlined,
              message: strings.noHiddenMessages,
            )
          : ListView.builder(
              itemCount: messages.length,
              itemBuilder: (context, index) => _HiddenRow(messages[index]),
            ),
    );
  }
}

class _HiddenRow extends StatelessWidget {
  const _HiddenRow(this.sms);

  final BlockedSms sms;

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
        sms.body,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: kBodyTextSize, color: kQuietTextColor),
      ),
    ],
    onTap: () => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => _HiddenMessageScreen(sms))),
  );
}

/// One hidden message in full. The text is plain, so a link in it cannot be
/// tapped, and there is no reply box.
class _HiddenMessageScreen extends StatelessWidget {
  const _HiddenMessageScreen(this.sms);

  final BlockedSms sms;

  @override
  Widget build(BuildContext context) => _TitledPage(
    // Isolated, so a "+" stays before the number in a right-to-left title.
    title: isPhoneNumber(sms.sender) ? '\u2066${sms.sender}\u2069' : sms.sender,
    child: ListView(
      children: [
        MessageBubble(
          message: Message(
            id: 'hidden',
            address: sms.sender,
            body: sms.body,
            timestamp: sms.timestamp,
            isIncoming: true,
          ),
        ),
      ],
    ),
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
