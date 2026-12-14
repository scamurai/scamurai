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

  /// True while there may be older messages than the ones loaded.
  bool _hasOlder = false;
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    _subscription = widget.repository.newMessages
        .where((m) => sameAddress(m.address, widget.address))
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

  /// Loads the newest page only, so a long history opens fast.
  Future<void> _load() async {
    final messages = await widget.repository.messages(widget.address);
    if (!mounted) return;
    if (_contactName == null) _findContactName(messages);
    setState(() {
      _messages = messages;
      _hasOlder = messages.length >= messagePageSize;
    });
  }

  /// Loads the page before the oldest message shown (user scrolled up).
  Future<void> _loadOlder() async {
    final messages = _messages;
    if (messages == null || messages.isEmpty || !_hasOlder || _loadingOlder) {
      return;
    }
    setState(() => _loadingOlder = true);
    final older = await widget.repository.messages(
      widget.address,
      before: messages.first.timestamp,
    );
    if (!mounted) return;
    final shown = {for (final m in messages) m.id};
    setState(() {
      _messages = [...older.where((m) => !shown.contains(m.id)), ...messages];
      _hasOlder = older.length >= messagePageSize;
      _loadingOlder = false;
    });
  }

  bool _onScroll(ScrollNotification notification) {
    // The list is reversed, so the end of the scroll is the oldest message.
    final position = notification.metrics;
    if (position.pixels >= position.maxScrollExtent - 400) _loadOlder();
    return false;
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
    final index = messages.indexWhere((m) => m.id == message.id);
    if (index >= 0) {
      // A message we already show changed, for example its send failed or
      // it was sent again (new time, so it moves to the bottom).
      setState(() {
        _messages = [...messages]
          ..[index] = message
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      });
      return;
    }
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
      return const LoadingIndicator();
    }
    // Reversed so the newest message sits just above the reply box and the
    // list opens scrolled to the bottom. One extra row at the top shows
    // progress while an older page loads.
    final extra = _hasOlder ? 1 : 0;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ListView.builder(
        reverse: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        itemCount: messages.length + extra,
        itemBuilder: (context, index) {
          if (index == messages.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: LoadingIndicator(),
            );
          }
          return MessageBubble(
            message: messages[messages.length - 1 - index],
            onRetry: widget.repository.resend,
          );
        },
      ),
    );
  }
}

/// One message. Incoming messages sit on the reading-start side (right in
/// Hebrew), sent messages on the other side, like other messaging apps.
class MessageBubble extends StatelessWidget {
  /// Creates a bubble for [message].
  const MessageBubble({super.key, required this.message, this.onRetry});

  /// The message to show.
  final Message message;

  /// Sends a [Message.failed] message again; null hides the button.
  final Future<void> Function(Message message)? onRetry;

  @override
  Widget build(BuildContext context) {
    final incoming = message.isIncoming;
    final strings = Strings.of(context);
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
              // Plain text: selectable text opened a copy / share menu on a
              // long press, which confused seniors and cost time to build.
              // A screen reader hears the text and its time as one item,
              // and "me:" before a message the user sent (sighted users
              // tell the two sides apart by colour and position).
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message.body,
                      semanticsLabel: incoming
                          ? null
                          : '${strings.youPrefix}${message.body}',
                      style: TextStyle(
                        fontSize: kBodyTextSize,
                        height: 1.35,
                        color: foreground,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _timeLabel(message.timestamp, strings),
                      style: TextStyle(
                        fontSize: kMinTextSize,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              ),
              if (message.failed) ...[
                const SizedBox(height: 6),
                _NotSent(message: message, onRetry: onRetry),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// White box under a sent message that did not go out: "not sent" in dark
/// red (with an icon, so it does not rely on colour alone) and a large
/// "send again" button that resends the same message.
class _NotSent extends StatefulWidget {
  const _NotSent({required this.message, required this.onRetry});

  final Message message;
  final Future<void> Function(Message message)? onRetry;

  @override
  State<_NotSent> createState() => _NotSentState();
}

class _NotSentState extends State<_NotSent> {
  bool _busy = false;

  Future<void> _retry() async {
    final onRetry = widget.onRetry;
    if (onRetry == null || _busy) return;
    setState(() => _busy = true);
    try {
      await onRetry(widget.message);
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
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFB00020);
    final strings = Strings.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error, color: red, size: 24),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  strings.notSent,
                  style: const TextStyle(
                    fontSize: kMinTextSize,
                    fontWeight: FontWeight.bold,
                    color: red,
                  ),
                ),
              ),
            ],
          ),
          if (widget.onRetry != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : _retry,
              icon: const Icon(Icons.refresh, size: 28),
              label: Text(strings.tryAgain),
            ),
          ],
        ],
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
