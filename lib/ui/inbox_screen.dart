import 'dart:async';

import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../sms/message_repository.dart';
import 'about_screen.dart';
import 'compose_screen.dart';
import 'conversation_screen.dart';
import 'format.dart';
import 'highlight.dart';
import 'notification_taps.dart';
import 'settings_screen.dart';
import 'strings.dart';
import 'theme.dart';
import 'whitelist_scope.dart';
import 'widgets.dart';

/// The list of conversations, newest first. Updates live when a message is
/// stored.
class InboxScreen extends StatefulWidget {
  /// Creates the inbox on [repository].
  const InboxScreen({
    super.key,
    required this.repository,
    required this.contacts,
    this.notificationTaps,
  });

  /// Where messages come from.
  final MessageRepository repository;

  /// Searched on the new-message screen.
  final ContactsRepository contacts;

  /// Tapped notifications open their conversation; null means none.
  final NotificationTaps? notificationTaps;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Message>? _conversations;
  StreamSubscription<Message>? _subscription;
  StreamSubscription<String>? _tapSubscription;

  /// Number of the newest [_load]; older loads drop their result.
  int _loadGeneration = 0;

  /// How many [_load] calls are waiting for the repository.
  int _loadsRunning = 0;

  /// True while the search bar is open (the "new message" button hides).
  bool _searching = false;
  final _searchController = TextEditingController();

  /// The text searched for, as typed.
  String _query = '';

  /// Messages whose text contains [_query], newest first; null while the
  /// search for the current text is still running.
  List<Message>? _messageHits;

  /// Number of the newest message search; older ones drop their result.
  int _searchGeneration = 0;

  /// Waits for a pause in typing before searching the SMS store.
  Timer? _searchDelay;

  @override
  void initState() {
    super.initState();
    final taps = widget.notificationTaps;
    if (taps != null) {
      _tapSubscription = taps.taps.listen(_openAddress);
      taps.takeLaunchConversation().then((address) {
        if (address != null) _openAddress(address);
      });
    }
    _subscription = widget.repository.newMessages.listen(_onNewMessage);
    _load();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _tapSubscription?.cancel();
    _searchDelay?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Moves the conversation of [message] to the top with it as the preview,
  /// without reading the whole SMS store again (that made the open chat
  /// stutter on every new message). Unknown senders still reload.
  void _onNewMessage(Message message) {
    final conversations = _conversations;
    final index =
        conversations?.indexWhere((c) => c.address == message.address) ?? -1;
    // A load that is still running may have read the store before this
    // message was saved; start a newer one so its result is not shown.
    if (conversations == null || index < 0 || _loadsRunning > 0) _load();
    if (conversations == null || index < 0) return;
    final previous = conversations[index];
    final updated = Message(
      id: message.id,
      address: message.address,
      body: message.body,
      timestamp: message.timestamp,
      isIncoming: message.isIncoming,
      contactName: message.contactName ?? previous.contactName,
    );
    setState(() {
      _conversations = [
        updated,
        for (var i = 0; i < conversations.length; i++)
          if (i != index) conversations[i],
      ];
    });
  }

  /// Reads the conversations again. Reads can finish out of order, so only
  /// the result of the newest load is shown: an older one that lands late
  /// would put back a list without the latest message.
  Future<void> _load() async {
    final generation = ++_loadGeneration;
    _loadsRunning++;
    final List<Message> conversations;
    try {
      conversations = await widget.repository.conversations();
    } finally {
      _loadsRunning--;
    }
    if (!mounted || generation != _loadGeneration) return;
    setState(() => _conversations = conversations);
  }

  /// Opens the conversation with [address] on top of the inbox (closing any
  /// other open screen first), for a tapped notification.
  Future<void> _openAddress(String address) async {
    if (!mounted) return;
    final known = _conversations?.where((c) => c.address == address);
    Navigator.of(context).popUntil((route) => route.isFirst);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          repository: widget.repository,
          address: address,
          contactName: known == null || known.isEmpty
              ? null
              : known.first.contactName,
          onSeen: widget.notificationTaps?.clear,
        ),
      ),
    );
    await _load();
  }

  /// Opens the conversation of [latest]. From a search result, [searchFor]
  /// opens it with that search showing, at the tapped message [latest].
  Future<void> _open(Message latest, {String? searchFor}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          repository: widget.repository,
          address: latest.address,
          contactName: latest.contactName,
          onSeen: widget.notificationTaps?.clear,
          searchFor: searchFor,
          showMessageId: searchFor == null ? null : latest.id,
        ),
      ),
    );
    await _load();
    if (_searching) _searchMessages(_query, delay: Duration.zero);
  }

  // ---------------------------------------------------------------- search

  void _openSearch() => setState(() => _searching = true);

  void _closeSearch() {
    _searchDelay?.cancel();
    _searchGeneration++;
    _searchController.clear();
    setState(() {
      _searching = false;
      _query = '';
      _messageHits = null;
    });
  }

  void _onQueryChanged(String text) {
    setState(() {
      _query = text;
      _messageHits = null;
    });
    _searchMessages(text);
  }

  /// Searches the text of every message, after a short pause in typing so
  /// the SMS store is not read on every letter.
  void _searchMessages(
    String text, {
    Duration delay = const Duration(milliseconds: 300),
  }) {
    _searchDelay?.cancel();
    final generation = ++_searchGeneration;
    if (text.trim().isEmpty) return;
    _searchDelay = Timer(delay, () async {
      List<Message> hits;
      try {
        hits = await widget.repository.search(text.trim());
      } catch (e) {
        // Show "nothing found" rather than a spinner that never stops.
        debugPrint('SafeSMS: inbox search failed: $e');
        hits = const [];
      }
      if (!mounted || generation != _searchGeneration) return;
      setState(() => _messageHits = hits);
    });
  }

  /// Conversations whose contact name or number has [_query] in it. A
  /// number matches however it is written: 050-123, 050123 or +97250123.
  List<Message> _matchingConversations(List<Message> conversations) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return const [];
    final digits = _localDigits(query);
    final isNumber =
        digits.length >= 2 && RegExp(r'^[\d\s+\-()]+$').hasMatch(query);
    return [
      for (final c in conversations)
        if ((c.contactName?.toLowerCase().contains(query) ?? false) ||
            c.address.toLowerCase().contains(query) ||
            (isNumber && _localDigits(c.address).contains(digits)))
          c,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return PopScope(
      // While searching, "back" closes the search, not the app.
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(strings.inboxTitle),
          actions: [
            if (!_searching) ...[
              if (WhitelistScope.maybeOf(context) != null)
                IconButton(
                  icon: const Icon(Icons.settings, size: 36),
                  tooltip: strings.settings,
                  constraints: const BoxConstraints(
                    minWidth: 64,
                    minHeight: 64,
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.search, size: 36),
                tooltip: strings.searchAll,
                constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
                onPressed: _openSearch,
              ),
              IconButton(
                tooltip: strings.about,
                onPressed: () => AboutScreen.open(context),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ],
        ),
        body: _searching ? _searchBody(strings) : _body(strings),
        floatingActionButton: _searching
            ? null
            : FloatingActionButton.extended(
                onPressed: _compose,
                icon: const Icon(Icons.edit, size: 28),
                label: Text(strings.newMessage),
              ),
      ),
    );
  }

  Future<void> _compose() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ComposeScreen(
          repository: widget.repository,
          contacts: widget.contacts,
        ),
      ),
    );
    await _load();
  }

  Widget _body(Strings strings) {
    final conversations = _conversations;
    if (conversations == null) {
      return const LoadingIndicator();
    }
    if (conversations.isEmpty) {
      return Center(child: Text(strings.inboxEmpty));
    }
    return ListView.separated(
      itemCount: conversations.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) => _ConversationTile(
        latest: conversations[index],
        onTap: () => _open(conversations[index]),
      ),
    );
  }
}

extension on _InboxScreenState {
  /// The search bar, and under it: the matching conversations, then the
  /// matching messages. With no text typed yet, the usual list.
  Widget _searchBody(Strings strings) {
    final query = _query.trim();
    final conversations = _matchingConversations(_conversations ?? const []);
    final hits = _messageHits;
    final results = <Widget>[];
    if (query.isNotEmpty) {
      if (conversations.isNotEmpty) {
        results.add(_SectionHeading(strings.searchConversations));
        for (final c in conversations) {
          results
            ..add(_ConversationTile(latest: c, onTap: () => _open(c)))
            ..add(const Divider(height: 1));
        }
      }
      if (hits == null) {
        results.add(
          const Padding(padding: EdgeInsets.all(24), child: LoadingIndicator()),
        );
      } else if (hits.isNotEmpty) {
        results.add(_SectionHeading(strings.searchMessages));
        for (final m in hits) {
          results
            ..add(
              _MessageHitTile(
                message: m,
                query: query,
                onTap: () => _open(m, searchFor: query),
              ),
            )
            ..add(const Divider(height: 1));
        }
      } else if (conversations.isEmpty) {
        results.add(
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              strings.searchNothingFound,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: kBodyTextSize),
            ),
          ),
        );
      }
    }
    return Column(
      children: [
        Material(
          color: kSearchPanelColor,
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SearchField(
              controller: _searchController,
              hint: strings.searchAllHint,
              closeLabel: strings.closeSearch,
              onChanged: _onQueryChanged,
              onClose: _closeSearch,
            ),
          ),
        ),
        Expanded(
          child: query.isEmpty
              ? _body(strings)
              : ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: results,
                ),
        ),
      ],
    );
  }
}

/// Digits of a phone number as written inside the country: +972 50... and
/// 050... both give 50...
String _localDigits(String text) {
  var digits = text.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('972')) digits = digits.substring(3);
  if (digits.length > 1 && digits.startsWith('0')) digits = digits.substring(1);
  return digits;
}

/// A bold heading over a group of search results.
class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFE3E8F2),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: const TextStyle(
            fontSize: kMinTextSize,
            fontWeight: FontWeight.bold,
            color: kTextColor,
          ),
        ),
      ),
    );
  }
}

/// One message found by the search: who it is with, when, and the text
/// around the match with the searched words marked.
class _MessageHitTile extends StatelessWidget {
  const _MessageHitTile({
    required this.message,
    required this.query,
    required this.onTap,
  });

  final Message message;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final snippet = snippetAround(message.body, query);
    final text = message.isIncoming ? snippet : '${strings.youPrefix}$snippet';
    final style = Theme.of(context).textTheme.bodyMedium;
    final marked = highlightSpan(text, query);
    return TappableRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: SenderName(
                    address: message.address,
                    contactName: message.contactName,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatMessageTime(
                    message.timestamp,
                    yesterday: strings.yesterday,
                  ),
                  style: const TextStyle(
                    fontSize: kMinTextSize,
                    color: Color(0xFF333333),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            marked == null
                ? Text(
                    text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  )
                : Text.rich(
                    marked,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
          ],
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.latest, required this.onTap});

  final Message latest;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final preview = latest.isIncoming
        ? latest.body
        : '${strings.youPrefix}${latest.body}';
    return TappableRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Decorative: the name next to it already says who it is.
            ExcludeSemantics(child: _Avatar(contactName: latest.contactName)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SenderName(
                          address: latest.address,
                          contactName: latest.contactName,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatMessageTime(
                          latest.timestamp,
                          yesterday: strings.yesterday,
                        ),
                        style: const TextStyle(
                          fontSize: kMinTextSize,
                          color: Color(0xFF333333),
                        ),
                      ),
                    ],
                  ),
                  if (latest.contactName != null) ...[
                    const SizedBox(height: 4),
                    const KnownContactLabel(),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.contactName});

  final String? contactName;

  @override
  Widget build(BuildContext context) {
    final name = contactName;
    return CircleAvatar(
      radius: 28,
      backgroundColor: name != null ? kPrimaryColor : const Color(0xFF616161),
      foregroundColor: Colors.white,
      child: name != null && name.isNotEmpty
          ? Text(
              name.characters.first,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            )
          : const Icon(Icons.person, size: 32),
    );
  }
}
