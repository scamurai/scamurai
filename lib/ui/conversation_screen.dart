import 'dart:async';

import 'package:flutter/material.dart';

import '../sms/message_repository.dart';
import 'format.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// Every message with one address, oldest at the top, with a reply box.
/// Updates live when a message with this address is stored.
class ConversationScreen extends StatefulWidget {
  /// Creates the conversation with [address].
  const ConversationScreen({
    super.key,
    required this.repository,
    required this.address,
    this.contactName,
    this.onSeen,
  });

  /// Where messages come from and are sent through.
  final MessageRepository repository;

  /// The other side's phone number or sender ID.
  final String address;

  /// Saved contact name, or null if [address] is not a saved contact.
  final String? contactName;

  /// Called with [address] when the conversation opens and when it closes,
  /// to remove its notification (messages that arrived meanwhile were seen).
  final void Function(String address)? onSeen;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  /// The contact name shown in the title: the one passed in, else the one
  /// the loaded messages carry, else the phone's contacts. Opening from a
  /// notification passes no name when the inbox has not loaded yet.
  late String? _contactName = widget.contactName;

  List<Message>? _messages;
  StreamSubscription<Message>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.repository.newMessages
        .where((m) => m.address == widget.address)
        .listen(_add);
    _load();
    widget.onSeen?.call(widget.address);
  }

  @override
  void dispose() {
    widget.onSeen?.call(widget.address);
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final messages = await widget.repository.messages(widget.address);
    if (!mounted) return;
    if (_contactName == null) _findContactName(messages);
    setState(() => _messages = messages);
  }

  Future<void> _findContactName(List<Message> messages) async {
    for (final m in messages) {
      final name = m.contactName;
      if (name != null) {
        setState(() => _contactName = name);
        return;
      }
    }
    final name = await widget.repository.contactName(widget.address);
    if (name != null && mounted) setState(() => _contactName = name);
  }

  void _add(Message message) {
    final messages = _messages;
    if (messages == null) {
      _load();
      return;
    }
    if (messages.any((m) => m.id == message.id)) return;
    setState(() => _messages = [...messages, message]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _contactName != null ? 96 : 72,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SenderName(
              address: widget.address,
              contactName: _contactName,
              style: Theme.of(context).appBarTheme.titleTextStyle,
            ),
            if (_contactName != null) const KnownContactLabel(onDark: true),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _messageList()),
            const Divider(height: 1),
            ReplyBox(
              onSend: (text) => widget.repository.send(widget.address, text),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageList() {
    final messages = _messages;
    if (messages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    // Reversed so the newest message sits just above the reply box and the
    // list opens scrolled to the bottom.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: messages.length,
      itemBuilder: (context, index) =>
          MessageBubble(message: messages[messages.length - 1 - index]),
    );
  }
}

/// One message. Incoming messages sit on the reading-start side (right in
/// Hebrew), sent messages on the other side, like other messaging apps.
class MessageBubble extends StatelessWidget {
  /// Creates a bubble for [message].
  const MessageBubble({super.key, required this.message});

  /// The message to show.
  final Message message;

  @override
  Widget build(BuildContext context) {
    final incoming = message.isIncoming;
    final background = incoming ? kIncomingBubbleColor : kPrimaryColor;
    final foreground = incoming ? kTextColor : Colors.white;
    return Align(
      alignment: incoming
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                message.body,
                style: TextStyle(
                  fontSize: kBodyTextSize,
                  height: 1.35,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _timeLabel(message.timestamp, Strings.of(context)),
                style: TextStyle(fontSize: kMinTextSize, color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `HH:mm` for today, otherwise the day followed by `HH:mm`.
String _timeLabel(DateTime time, Strings strings) {
  final day = formatMessageTime(time, yesterday: strings.yesterday);
  final clock = formatClock(time);
  return day == clock ? clock : '$day $clock';
}

/// A large text field and send button. Clears itself after a successful send.
class ReplyBox extends StatefulWidget {
  /// Creates the reply box; [onSend] gets the trimmed text.
  const ReplyBox({super.key, required this.onSend});

  /// Sends the text. If it throws, the text stays in the box.
  final Future<void> Function(String text) onSend;

  @override
  State<ReplyBox> createState() => _ReplyBoxState();
}

class _ReplyBoxState extends State<ReplyBox> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(text);
      _controller.clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              Strings.of(context).sendFailed,
              style: const TextStyle(fontSize: kBodyTextSize),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: kBodyTextSize),
              decoration: InputDecoration(hintText: strings.replyHint),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: _sending ? null : _send,
            icon: const Icon(Icons.send, size: 28),
            label: Text(strings.send),
          ),
        ],
      ),
    );
  }
}
