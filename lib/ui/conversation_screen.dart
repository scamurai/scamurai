import 'dart:async';
import 'dart:math' as math;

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

  final _scroll = ScrollController();

  /// The bubbles built right now, by message id, so a search result can be
  /// scrolled into view once it is built.
  final _built = <String, BuildContext>{};

  /// True while the search bar is open (it replaces the reply box).
  bool _searching = false;

  /// True while the search loads the older pages, so it covers every message.
  bool _loadingAll = false;

  final _searchController = TextEditingController();

  /// The text searched for, as typed.
  String _query = '';

  /// Ids of the messages that contain [_query], newest first.
  List<String> _matchIds = const [];

  /// Index in [_matchIds] of the result shown (0 is the newest).
  int _current = 0;

  /// Bumped on every jump, so an older jump still scrolling stops.
  int _jumpToken = 0;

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
    _scroll.dispose();
    _searchController.dispose();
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
    if (_searching) _refreshMatches();
  }

  // ---------------------------------------------------------------- search

  /// Opens the search bar and loads the rest of the conversation, so the
  /// search finds old messages too, not only the newest page.
  Future<void> _openSearch() async {
    setState(() => _searching = true);
    if (!_hasOlder) return;
    setState(() => _loadingAll = true);
    while (mounted && _searching && _hasOlder) {
      if (_loadingOlder) {
        // A page the scroll asked for is still loading; wait for it.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        continue;
      }
      await _loadOlder();
    }
    if (!mounted) return;
    setState(() => _loadingAll = false);
    if (_searching) _onQueryChanged(_query);
  }

  void _closeSearch() {
    _jumpToken++;
    _searchController.clear();
    setState(() {
      _searching = false;
      _query = '';
      _matchIds = const [];
      _current = 0;
    });
  }

  /// Ids of the messages whose text contains [_query], newest first.
  List<String> _findMatches() {
    final query = _query.trim().toLowerCase();
    final messages = _messages;
    if (query.isEmpty || messages == null) return const [];
    return [
      for (final m in messages.reversed)
        if (m.body.toLowerCase().contains(query)) m.id,
    ];
  }

  /// New search text: start again from the newest result.
  void _onQueryChanged(String text) {
    setState(() {
      _query = text;
      _matchIds = _findMatches();
      _current = 0;
    });
    _showCurrent();
  }

  /// The messages changed while searching: keep the result shown.
  void _refreshMatches() {
    final shown = _matchIds.isEmpty ? null : _matchIds[_current];
    final matches = _findMatches();
    final index = shown == null ? -1 : matches.indexOf(shown);
    setState(() {
      _matchIds = matches;
      _current = index >= 0 ? index : 0;
    });
  }

  /// Moves [delta] results: +1 is the next older one, -1 the next newer.
  void _move(int delta) {
    final next = _current + delta;
    if (next < 0 || next >= _matchIds.length) return;
    setState(() => _current = next);
    _showCurrent();
  }

  /// Scrolls until the current result's bubble is built, then centers it.
  /// The list builds only the bubbles near the screen and their heights
  /// differ, so it moves a screen at a time towards the result.
  Future<void> _showCurrent() async {
    final token = ++_jumpToken;
    final messages = _messages;
    if (messages == null || _matchIds.isEmpty) return;
    final id = _matchIds[_current];
    final indexOf = {
      for (var i = 0; i < messages.length; i++) messages[i].id: i,
    };
    final target = indexOf[id];
    if (target == null) return;
    await WidgetsBinding.instance.endOfFrame;
    for (var step = 0; step < 500; step++) {
      if (!mounted || token != _jumpToken || !_scroll.hasClients) return;
      final context = _built[id];
      if (context != null && context.mounted) {
        await Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
        );
        return;
      }
      final shown = [
        for (final builtId in _built.keys)
          if (indexOf[builtId] != null) indexOf[builtId]!,
      ];
      if (shown.isEmpty) return;
      // The list is reversed: a larger offset shows older messages.
      final older = target < shown.reduce(math.min);
      final position = _scroll.position;
      final stepSize = position.viewportDimension * 0.9;
      final next = (position.pixels + (older ? stepSize : -stepSize)).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (next == position.pixels) return;
      position.jumpTo(next);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return PopScope(
      // While searching, "back" closes the search, not the conversation.
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: _scaffold(context, strings),
    );
  }

  Widget _scaffold(BuildContext context, Strings strings) {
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
        actions: [
          if (!_searching)
            IconButton(
              icon: const Icon(Icons.search, size: 36),
              tooltip: strings.search,
              constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
              onPressed: _messages == null ? null : _openSearch,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_searching) _searchBar(strings),
            Expanded(child: _messageList()),
            if (!_searching) ...[
              const Divider(height: 1),
              ReplyBox(
                onSend: (text) => widget.repository.send(widget.address, text),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// A large search field with a close button, and under it which result
  /// is shown and two big arrow buttons: up for older, down for newer.
  Widget _searchBar(Strings strings) {
    final total = _matchIds.length;
    final hasQuery = _query.trim().isNotEmpty;
    const buttonSize = BoxConstraints(minWidth: 64, minHeight: 64);
    return Material(
      color: const Color(0xFFF1F4FA),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: kBodyTextSize),
                    decoration: InputDecoration(
                      hintText: strings.searchHint,
                      prefixIcon: const Icon(Icons.search, size: 30),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    onChanged: _onQueryChanged,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.close, size: 34),
                  tooltip: strings.closeSearch,
                  constraints: buttonSize,
                  onPressed: _closeSearch,
                ),
              ],
            ),
            if (hasQuery || _loadingAll) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _loadingAll
                        ? const Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: SizedBox.square(
                              dimension: 28,
                              child: CircularProgressIndicator(),
                            ),
                          )
                        : Text(
                            total == 0
                                ? strings.searchNoResults
                                : strings.resultOf(_current + 1, total),
                            style: const TextStyle(
                              fontSize: kMinTextSize,
                              fontWeight: FontWeight.bold,
                              color: kTextColor,
                            ),
                          ),
                  ),
                  IconButton.filled(
                    icon: const Icon(Icons.keyboard_arrow_up, size: 40),
                    tooltip: strings.olderResult,
                    constraints: buttonSize,
                    onPressed: _current < total - 1 ? () => _move(1) : null,
                  ),
                  const SizedBox(width: 12),
                  IconButton.filled(
                    icon: const Icon(Icons.keyboard_arrow_down, size: 40),
                    tooltip: strings.newerResult,
                    constraints: buttonSize,
                    onPressed: _current > 0 ? () => _move(-1) : null,
                  ),
                ],
              ),
            ],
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
        controller: _scroll,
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
          final message = messages[messages.length - 1 - index];
          final isMatch = _searching && _matchIds.contains(message.id);
          return _Tracked(
            key: ValueKey(message.id),
            id: message.id,
            built: _built,
            child: MessageBubble(
              message: message,
              onRetry: widget.repository.resend,
              highlight: isMatch ? _query.trim() : null,
              isCurrentResult: isMatch && _matchIds[_current] == message.id,
            ),
          );
        },
      ),
    );
  }
}

/// Notes in [built] that the bubble of message [id] is built, while it is.
class _Tracked extends StatefulWidget {
  const _Tracked({
    super.key,
    required this.id,
    required this.built,
    required this.child,
  });

  final String id;
  final Map<String, BuildContext> built;
  final Widget child;

  @override
  State<_Tracked> createState() => _TrackedState();
}

class _TrackedState extends State<_Tracked> {
  @override
  void initState() {
    super.initState();
    widget.built[widget.id] = context;
  }

  @override
  void didUpdateWidget(_Tracked old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      if (identical(old.built[old.id], context)) old.built.remove(old.id);
      widget.built[widget.id] = context;
    }
  }

  @override
  void dispose() {
    if (identical(widget.built[widget.id], context)) {
      widget.built.remove(widget.id);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Yellow behind searched text, and the frame around the result shown.
const Color kSearchHighlightColor = Color(0xFFFFD54F);
const Color kSearchCurrentColor = Color(0xFFE65100);

/// One message. Incoming messages sit on the reading-start side (right in
/// Hebrew), sent messages on the other side, like other messaging apps.
class MessageBubble extends StatelessWidget {
  /// Creates a bubble for [message].
  const MessageBubble({
    super.key,
    required this.message,
    this.onRetry,
    this.highlight,
    this.isCurrentResult = false,
  });

  /// The message to show.
  final Message message;

  /// Sends a [Message.failed] message again; null hides the button.
  final Future<void> Function(Message message)? onRetry;

  /// Searched text to mark in yellow wherever it appears; null marks none.
  final String? highlight;

  /// True for the search result being shown: the bubble gets a thick frame.
  final bool isCurrentResult;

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
            border: isCurrentResult
                ? Border.all(color: kSearchCurrentColor, width: 4)
                : null,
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
                    _body(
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

extension on MessageBubble {
  /// The message text, with every match of [highlight] in black on yellow.
  Widget _body({String? semanticsLabel, required TextStyle style}) {
    final body = message.body;
    final query = highlight?.toLowerCase() ?? '';
    final lower = body.toLowerCase();
    // Lower-casing keeps positions for Hebrew, Arabic and English; if it
    // does not (rare letters), show the text without marks.
    if (query.isEmpty ||
        lower.length != body.length ||
        !lower.contains(query)) {
      return Text(body, semanticsLabel: semanticsLabel, style: style);
    }
    const mark = TextStyle(
      backgroundColor: kSearchHighlightColor,
      color: kTextColor,
      fontWeight: FontWeight.bold,
    );
    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final found = lower.indexOf(query, start);
      if (found < 0) break;
      if (found > start) {
        spans.add(TextSpan(text: body.substring(start, found)));
      }
      final end = found + query.length;
      spans.add(TextSpan(text: body.substring(found, end), style: mark));
      start = end;
    }
    if (start < body.length) spans.add(TextSpan(text: body.substring(start)));
    return Text.rich(
      TextSpan(children: spans),
      semanticsLabel: semanticsLabel,
      style: style,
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
