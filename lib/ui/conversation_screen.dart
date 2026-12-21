import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../sms/message_repository.dart';
import 'format.dart';
import 'highlight.dart';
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
    this.searchFor,
    this.showMessageId,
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

  /// Opens with the search bar already showing this text (from the inbox
  /// search), or null for a normal open.
  final String? searchFor;

  /// With [searchFor]: the result to show first, the message the user
  /// tapped in the inbox search.
  final String? showMessageId;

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

  /// True while the search waits for the SMS store: for the results, or
  /// for the older page that holds the result to show.
  bool _searchPending = false;

  /// Number of the newest search; older ones drop their result.
  int _searchGeneration = 0;

  /// Waits for a pause in typing before searching the SMS store.
  Timer? _searchDelay;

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
    _searchDelay?.cancel();
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Loads the newest page only, so a long history opens fast.
  Future<void> _load() async {
    final messages = await widget.repository.messages(widget.address);
    if (!mounted) return;
    if (_contactName == null) _findContactName(messages);
    final firstLoad = _messages == null;
    setState(() {
      _messages = messages;
      _hasOlder = messages.length >= messagePageSize;
    });
    final searchFor = widget.searchFor;
    if (firstLoad && searchFor != null && searchFor.trim().isNotEmpty) {
      _searchController.text = searchFor;
      _query = searchFor;
      _openSearch(showId: widget.showMessageId);
    }
  }

  /// Loads up to [limit] messages before the oldest one shown (the user
  /// scrolled up, or a search result is older). Returns false if the load
  /// failed, so a caller that loops stops.
  Future<bool> _loadOlder({int limit = messagePageSize}) async {
    final messages = _messages;
    if (messages == null || messages.isEmpty || !_hasOlder || _loadingOlder) {
      return true;
    }
    setState(() => _loadingOlder = true);
    final List<Message> older;
    try {
      older = await widget.repository.messages(
        widget.address,
        before: messages.first.timestamp,
        limit: limit,
      );
    } catch (e) {
      debugPrint('SafeSMS: loading older messages failed: $e');
      if (mounted) setState(() => _loadingOlder = false);
      return false;
    }
    if (!mounted) return false;
    final current = _messages ?? messages;
    final shown = {for (final m in current) m.id};
    setState(() {
      _messages = [...older.where((m) => !shown.contains(m.id)), ...current];
      _hasOlder = older.length >= limit;
      _loadingOlder = false;
    });
    return true;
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
    if (_searching) _addIfMatch(message);
  }

  // ---------------------------------------------------------------- search

  /// Most results one search shows.
  static const _maxResults = 500;

  /// Opens the search bar (with text already in it when opened from the
  /// inbox search, showing the message [showId]).
  void _openSearch({String? showId}) {
    setState(() => _searching = true);
    if (_query.trim().isNotEmpty) {
      _runSearch(showId: showId, delay: Duration.zero);
    }
  }

  void _closeSearch() {
    _jumpToken++;
    _searchGeneration++;
    _searchDelay?.cancel();
    _searchController.clear();
    setState(() {
      _searching = false;
      _searchPending = false;
      _query = '';
      _matchIds = const [];
      _current = 0;
    });
  }

  /// New search text: start again from the newest result.
  void _onQueryChanged(String text) {
    setState(() {
      _query = text;
      _matchIds = const [];
      _current = 0;
    });
    _runSearch();
  }

  /// Asks the SMS store for this conversation's messages that have
  /// [_query]: one query however long the conversation is, after a short
  /// pause in typing. Shows the newest result, or [showId] if it is one.
  void _runSearch({
    String? showId,
    Duration delay = const Duration(milliseconds: 250),
  }) {
    _searchDelay?.cancel();
    _jumpToken++;
    final generation = ++_searchGeneration;
    final query = _query.trim();
    if (query.isEmpty) {
      setState(() => _searchPending = false);
      return;
    }
    setState(() => _searchPending = true);
    _searchDelay = Timer(delay, () async {
      List<Message> found;
      try {
        found = await widget.repository.search(
          query,
          address: widget.address,
          limit: _maxResults,
        );
      } catch (e) {
        debugPrint('SafeSMS: search in a conversation failed: $e');
        found = const [];
      }
      if (!mounted || generation != _searchGeneration) return;
      final ids = [for (final m in found) m.id];
      final index = showId == null ? -1 : ids.indexOf(showId);
      setState(() {
        _matchIds = ids;
        _current = index >= 0 ? index : 0;
        _searchPending = false;
      });
      _showCurrent();
    });
  }

  /// A message arrived while searching: if it has the text, it becomes the
  /// newest result, and the result shown stays the same.
  void _addIfMatch(Message message) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty || _matchIds.contains(message.id)) return;
    if (!message.body.toLowerCase().contains(query)) return;
    setState(() {
      _matchIds = [message.id, ..._matchIds];
      if (_matchIds.length > 1) _current++;
    });
  }

  bool _isLoaded(String id) => _messages?.any((m) => m.id == id) ?? false;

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
    if (_matchIds.isEmpty) return;
    final id = _matchIds[_current];
    // Only the newest messages are loaded; load older pages until the
    // result is among them.
    if (!_isLoaded(id)) {
      setState(() => _searchPending = true);
      while (mounted && token == _jumpToken && _hasOlder && !_isLoaded(id)) {
        if (_loadingOlder) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          continue;
        }
        if (!await _loadOlder(limit: _maxResults)) break;
      }
      if (!mounted || token != _jumpToken) return;
      setState(() => _searchPending = false);
    }
    final messages = _messages;
    if (messages == null) return;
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
      // While searching, "back" closes the search, not the conversation;
      // but opened from the inbox search, it goes back to those results.
      canPop: !_searching || widget.searchFor != null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: _scaffold(context, strings),
    );
  }

  Widget _scaffold(BuildContext context, Strings strings) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (_searching) ...[
              _searchBar(strings),
              Expanded(child: _messageList(top: 12)),
            ] else ...[
              // The messages scroll away under the floating header.
              Expanded(
                child: Stack(
                  children: [
                    _messageList(top: _contactName != null ? 190 : 160),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: _Fade(child: _header(strings)),
                    ),
                  ],
                ),
              ),
              ReplyBox(
                onSend: (text) => widget.repository.send(widget.address, text),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Back and search in round glass, and between them who the conversation
  /// is with: their picture, with their name on glass across its bottom.
  Widget _header(Strings strings) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const GlassIconButton(child: BackButton(color: kTextColor)),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ContactAvatar(contactName: _contactName, size: 72),
                // The name's card overlaps the picture, as one badge.
                Transform.translate(
                  offset: const Offset(0, -10),
                  child: GlassPanel(
                    radius: 24,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
                      child: Semantics(
                        header: true,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SenderName(
                              address: widget.address,
                              contactName: _contactName,
                            ),
                            if (_contactName != null) const KnownContactLabel(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          GlassIconButton.icon(
            icon: Icons.search,
            label: strings.search,
            onPressed: _messages == null ? null : _openSearch,
          ),
        ],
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
      color: kSearchPanelColor,
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SearchField(
              controller: _searchController,
              hint: strings.searchHint,
              closeLabel: strings.closeSearch,
              onChanged: _onQueryChanged,
              onClose: _closeSearch,
              // Not when opened from the inbox search: the keyboard would
              // cover the message the user tapped.
              autofocus: widget.searchFor == null,
            ),
            if (hasQuery || _searchPending) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _searchPending
                        ? const Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: SizedBox.square(
                              dimension: 28,
                              child: CircularProgressIndicator(),
                            ),
                          )
                        // A live region: a screen reader reads the new
                        // position aloud each time the arrows move it.
                        : Semantics(
                            liveRegion: true,
                            child: Text(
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

  /// The messages, with [top] of room above the oldest one.
  Widget _messageList({required double top}) {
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
        padding: EdgeInsets.only(top: top, bottom: 8),
        itemCount: messages.length + extra,
        itemBuilder: (context, index) {
          if (index == messages.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: LoadingIndicator(),
            );
          }
          final at = messages.length - 1 - index;
          final message = messages[at];
          // Only the last message in a row from one side points.
          final hasTail =
              index == 0 || messages[at + 1].isIncoming != message.isIncoming;
          final isMatch = _searching && _matchIds.contains(message.id);
          return _Tracked(
            key: ValueKey(message.id),
            id: message.id,
            built: _built,
            child: MessageBubble(
              message: message,
              onRetry: widget.repository.resend,
              hasTail: hasTail,
              highlight: isMatch ? _query.trim() : null,
              isCurrentResult: isMatch && _matchIds[_current] == message.id,
            ),
          );
        },
      ),
    );
  }
}

/// White that fades out at the bottom, so messages scroll away under the
/// floating header instead of being cut off.
class _Fade extends StatelessWidget {
  const _Fade({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
        stops: [0, 0.72, 1],
      ),
    ),
    child: child,
  );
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

/// One message. Incoming messages sit on the reading-start side (right in
/// Hebrew), sent messages on the other side, like other messaging apps.
class MessageBubble extends StatelessWidget {
  /// Creates a bubble for [message].
  const MessageBubble({
    super.key,
    required this.message,
    this.onRetry,
    this.hasTail = true,
    this.highlight,
    this.isCurrentResult = false,
  });

  /// The message to show.
  final Message message;

  /// Sends a [Message.failed] message again; null hides the button.
  final Future<void> Function(Message message)? onRetry;

  /// Draws the small tail at the bottom corner, on the last message in a
  /// row from one side.
  final bool hasTail;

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
          margin: EdgeInsets.fromLTRB(16, 3, 16, hasTail ? 12 : 3),
          child: CustomPaint(
            painter: _BubblePainter(
              color: background,
              tailOnRight: hasTail
                  ? incoming ==
                        (Directionality.of(context) == TextDirection.rtl)
                  : null,
              frame: isCurrentResult ? kSearchCurrentColor : null,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 11, 18, 11),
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
                        Text(
                          _timeLabel(message.timestamp, strings),
                          style: TextStyle(
                            fontSize: kMinTextSize,
                            color: incoming
                                ? const Color(0xFF4A4A52)
                                : foreground,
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
        ),
      ),
    );
  }
}

/// A rounded bubble with an optional small tail at a bottom corner, and an
/// optional thick frame.
class _BubblePainter extends CustomPainter {
  const _BubblePainter({
    required this.color,
    required this.tailOnRight,
    this.frame,
  });

  final Color color;

  /// Null draws no tail.
  final bool? tailOnRight;

  /// Colour of the frame round the search result shown; null draws none.
  final Color? frame;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(24),
    );
    canvas.drawRRect(shape, paint);
    final frame = this.frame;
    if (frame != null) {
      canvas.drawRRect(
        shape.deflate(2),
        Paint()
          ..color = frame
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }
    final onRight = tailOnRight;
    if (onRight == null) return;
    if (!onRight) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w, h - 24)
        ..quadraticBezierTo(w, h - 6, w + 7, h + 1)
        ..quadraticBezierTo(w - 8, h + 2, w - 18, h - 6)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.color != color ||
      old.tailOnRight != tailOnRight ||
      old.frame != frame;
}

extension on MessageBubble {
  /// The message text, with every match of [highlight] in black on yellow.
  Widget _body({String? semanticsLabel, required TextStyle style}) {
    final marked = highlightSpan(message.body, highlight);
    if (marked == null) {
      return Text(message.body, semanticsLabel: semanticsLabel, style: style);
    }
    return Text.rich(marked, semanticsLabel: semanticsLabel, style: style);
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
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: const Color(0xFF8A8A93)),
        boxShadow: kFloatShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // At the reading start: the right, in Hebrew and Arabic. Only
          // there when there is something to send.
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, value, _) => value.text.trim().isEmpty
                // As tall as the button, so the box does not jump.
                ? const SizedBox(height: 64)
                : FilledButton.icon(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.arrow_upward, size: 26),
                    label: Text(strings.send),
                  ),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: kBodyTextSize),
              decoration: InputDecoration(
                hintText: strings.replyHint,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
