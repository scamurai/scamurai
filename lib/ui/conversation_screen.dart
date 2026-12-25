import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../sms/message_repository.dart';
import 'format.dart';
import 'message_links.dart';
import 'message_picture.dart';
import 'message_trust.dart';
import 'report_button.dart';
import 'scam_link_warning.dart';
import 'strings.dart';
import 'theme.dart';
import 'trust_sender_bar.dart';
import 'widgets.dart';

export 'widgets.dart' show MessageBubble, ReplyBox;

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

  ContactsRepository? _contacts;

  /// The numbers saved in the phone's contacts. Only they and trusted senders
  /// may send a link that opens.
  Set<String> _savedNumbers = const {};

  List<Message>? _messages;
  StreamSubscription<Message>? _subscription;

  /// Reads the name again when the user returns to the app: they may have
  /// just saved the sender as a contact.
  late final AppLifecycleListener _lifecycle;

  /// True while there may be older messages than the ones loaded.
  bool _hasOlder = false;
  bool _loadingOlder = false;

  /// The received message whose report button the user opened, by a tap.
  String? _reportOpenFor;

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
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _readContactName();
        _readSavedNumbers();
      },
    );
    _load();
    widget.onSeen?.call(widget.address);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final contacts = ContactsScope.maybeOf(context);
    if (contacts == _contacts) return;
    _contacts = contacts;
    _readSavedNumbers();
  }

  @override
  void dispose() {
    widget.onSeen?.call(widget.address);
    _subscription?.cancel();
    _lifecycle.dispose();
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
    await _readContactName();
  }

  /// Null when the user deleted the contact.
  Future<void> _readContactName() async {
    final name = await widget.repository.contactName(widget.address);
    if (mounted) setState(() => _contactName = name);
  }

  Future<void> _readSavedNumbers() async {
    final numbers = await readSavedNumbers(_contacts);
    if (mounted) setState(() => _savedNumbers = numbers);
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
    // Each step is a screen, so this is enough for thousands of messages.
    for (var step = 0; step < 3000; step++) {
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

  /// Below this height (of the space above the keyboard) the header drops
  /// the picture, so that the message being answered stays readable. Grows
  /// with the phone's text size, because the messages do too.
  static const _fullHeaderMinHeight = 460.0;

  /// Below this height, such as on a phone on its side or a small one with
  /// very large text, the messages would have no room beside the sender's bar.
  static double _shortHeight(TextScaler textScaler) =>
      260 + 220 * _growth(textScaler);

  /// How much larger the messages are than at the normal text size. Android
  /// makes large sizes grow less than small ones, so a height such as 460
  /// must not be scaled as if it were a text size.
  static double _growth(TextScaler textScaler) =>
      textScaler.scale(kBodyTextSize) / kBodyTextSize;

  Widget _scaffold(BuildContext context, Strings strings) {
    final textScaler = MediaQuery.textScalerOf(context);
    // While the user types, the space goes to the message being answered.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final hasIncoming = _messages?.any((m) => m.isIncoming) ?? false;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final short = constraints.maxHeight < _shortHeight(textScaler);
            // At the top, far from the reply box, so that it is not pressed
            // by mistake while writing. The messages start under it. On a
            // short screen it scrolls away with them, above the oldest one.
            final senderBar =
                !_searching && !typing && hasIncoming && _hasSenderBar(context)
                ? BlockedSenderBar(
                    address: widget.address,
                    child: TrustSenderBar(
                      address: widget.address,
                      isContact: _contactName != null,
                    ),
                  )
                : null;
            final fixedBar = short ? null : senderBar;
            // The picture gives way sooner when the bar needs room as well.
            final compact =
                _searching ||
                short ||
                constraints.maxHeight <
                    textScaler.scale(_fullHeaderMinHeight) +
                        (fixedBar == null ? 0 : 100);
            final floating = !compact && fixedBar == null;
            // Room above the oldest message, clear of the floating header.
            final top = !floating
                ? 12.0
                : 130 + textScaler.scale(_senderLevel == null ? 30 : 60);
            return Column(
              children: [
                if (compact)
                  _compactHeader(
                    strings,
                    // Beside each other only where there is width for both.
                    oneLine: short && constraints.maxWidth > 500,
                  ),
                if (!compact && !floating) _header(strings, bottom: 0),
                ?fixedBar,
                if (_searching) _searchBar(strings),
                Expanded(
                  // Keeps its place in the list when the header changes.
                  key: const ValueKey('messages'),
                  child: Stack(
                    children: [
                      _messageList(top: top, first: short ? senderBar : null),
                      // The messages scroll away under the floating header.
                      if (floating)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: HeaderFade(child: _header(strings)),
                        ),
                    ],
                  ),
                ),
                if (!_searching)
                  ReplyBox(
                    onSend: (text) =>
                        widget.repository.send(widget.address, text),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Whether there is something to say or do about the sender: trust them, or
  /// stop blocking them.
  bool _hasSenderBar(BuildContext context) =>
      (ReportScope.maybeOf(context)?.isBlocked(widget.address) ?? false) ||
      TrustSenderBar.canTrust(
        context,
        widget.address,
        isContact: _contactName != null,
      );

  /// Back and search in round buttons, and between them who the conversation
  /// is with: their picture, with their name on a card across its bottom.
  /// [bottom] is the room under it, where it fades out over the messages.
  Widget _header(Strings strings, {double bottom = 26}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 12, 14, bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassIconButton.back(),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ContactAvatar(contactName: _contactName, size: 72),
                // The name's card overlaps the picture, as one badge.
                Transform.translate(
                  offset: const Offset(0, -10),
                  child: _nameCard(),
                ),
              ],
            ),
          ),
          _searchButton(strings),
        ],
      ),
    );
  }

  /// The header without the picture, for a short screen, an open keyboard
  /// and searching. It never hides who the conversation is with.
  Widget _compactHeader(Strings strings, {required bool oneLine}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Row(
        children: [
          GlassIconButton.back(),
          Expanded(
            child: Center(heightFactor: 1, child: _nameCard(oneLine: oneLine)),
          ),
          if (!_searching) _searchButton(strings),
        ],
      ),
    );
  }

  /// The sender's one trust label, or null while they sent nothing and are
  /// nobody the user or the app knows.
  TrustLevel? get _senderLevel {
    final level = senderLevelOf(
      context,
      widget.address,
      isContact: _contactName != null,
    );
    final hasIncoming = _messages?.any((m) => m.isIncoming) ?? false;
    return level == TrustLevel.unknownSender && !hasIncoming ? null : level;
  }

  /// The name or number, and how far the sender can be trusted. The messages
  /// do not repeat it. [oneLine] puts the two beside each other.
  Widget _nameCard({bool oneLine = false}) {
    final name = SenderName(address: widget.address, contactName: _contactName);
    final level = _senderLevel;
    final label = level == null ? null : TrustLabel(level);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: GlassPanel(
        radius: 24,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          child: Semantics(
            header: true,
            // A screen reader says this when the conversation opens.
            namesRoute: true,
            child: oneLine
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: name),
                      if (label != null) ...[
                        const SizedBox(width: 12),
                        Flexible(child: label),
                      ],
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [name, ?label],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _searchButton(Strings strings) => GlassIconButton.icon(
    icon: Icons.search,
    label: strings.search,
    onPressed: _messages == null ? null : _openSearch,
  );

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

  /// The messages, with [top] of room above the oldest one, and [first] above
  /// it.
  Widget _messageList({required double top, Widget? first}) {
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
        itemCount: messages.length + extra + (first == null ? 0 : 1),
        itemBuilder: (context, index) {
          if (index == messages.length + extra) return first;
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
          final warnUnderPicture = _warnsUnderPicture(message);
          final bubble = MessageWithPictures(
            message: message,
            repository: widget.repository,
            bubble: (shown) {
              final bubble = MessageBubble(
                message: shown,
                onRetry: widget.repository.resend,
                hasTail: hasTail,
                highlight: isMatch ? _query.trim() : null,
                isCurrentResult: isMatch && _matchIds[_current] == message.id,
                showDay: false,
                links: openableLinks(
                  context,
                  shown,
                  savedNumbers: _savedNumbers,
                ),
                onOpenLink: (uri) => askToOpenLink(this.context, uri, shown),
              );
              if (!warnUnderPicture) return bubble;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_messageLabel(message), bubble],
              );
            },
          );
          final row = _reportable(
            message,
            message.isIncoming ? _received(message, bubble) : bubble,
          );
          final startsDay =
              at == 0 ||
              !isSameDay(messages[at - 1].timestamp, message.timestamp);
          // The heading is outside: a search scrolls to the message alone.
          return Column(
            key: ValueKey(message.id),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (startsDay) DayHeading(message.timestamp),
              _Tracked(
                key: const ValueKey('message'),
                id: message.id,
                built: _built,
                child: row,
              ),
            ],
          );
        },
      ),
    );
  }

  /// A received message with its report button. Every message has one, but a
  /// button under each would bury the conversation: it shows under the newest
  /// received message of someone who is not a contact, and under a message
  /// the user taps.
  Widget _reportable(Message message, Widget bubble) {
    if (!message.isIncoming || ReportScope.maybeOf(context) == null) {
      return bubble;
    }
    final isOpen = _reportOpenFor == message.id;
    final isNewest =
        _contactName == null &&
        _messages?.lastWhere((m) => m.isIncoming).id == message.id;
    final tappable = Semantics(
      onTapHint: Strings.of(context).reportMessage,
      child: GestureDetector(
        onTap: () =>
            setState(() => _reportOpenFor = isOpen ? null : message.id),
        child: bubble,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MergeSemanticsIf(!_hasLinks(message), child: tappable),
        if (!_searching && (isOpen || isNewest))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ReportButton(sender: message.address, body: message.body),
          ),
      ],
    );
  }

  /// Whether the scam warning of [message] stands between its picture and its
  /// text. The conversation opens at the bottom, so above a tall picture the
  /// warning would be off the screen while the link is on it.
  bool _warnsUnderPicture(Message message) =>
      message.pictures.isNotEmpty &&
      MessageTrustLabel.isWarning(context, message, contactName: _contactName);

  /// Whether something is special about [message] itself, and not only about
  /// its sender, who is at the top: it passed the link checks, or it links to
  /// a known scam website.
  bool _hasMessageLabel(Message message) =>
      trustLevelOf(context, message, contactName: _contactName) ==
          TrustLevel.checked ||
      MessageTrustLabel.isWarning(context, message, contactName: _contactName);

  Widget _messageLabel(Message message) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
    child: MessageTrustLabel(
      message,
      contactName: _contactName,
      fullWarning: true,
    ),
  );

  /// Whether [message] has a link to open. Then a screen reader reads its
  /// parts one by one: merged, it could report the message but not open the
  /// link.
  bool _hasLinks(Message message) =>
      openableLinks(context, message, savedNumbers: _savedNumbers).isNotEmpty;

  /// A received message, under "Checked" or a warning if it has one, read as
  /// one by a screen reader unless it [_hasLinks].
  Widget _received(Message message, Widget bubble) => MergeSemanticsIf(
    !_hasLinks(message),
    key: const ValueKey('received'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_hasMessageLabel(message) && !_warnsUnderPicture(message))
          _messageLabel(message),
        bubble,
      ],
    ),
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
