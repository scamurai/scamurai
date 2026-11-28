import 'dart:async';

import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../sms/message_repository.dart';
import 'compose_screen.dart';
import 'conversation_screen.dart';
import 'format.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// The list of conversations, newest first. Updates live when a message is
/// stored.
class InboxScreen extends StatefulWidget {
  /// Creates the inbox on [repository].
  const InboxScreen({
    super.key,
    required this.repository,
    required this.contacts,
  });

  /// Where messages come from.
  final MessageRepository repository;

  /// Searched on the new-message screen.
  final ContactsRepository contacts;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Message>? _conversations;
  StreamSubscription<Message>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.repository.newMessages.listen(_onNewMessage);
    _load();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  /// Moves the conversation of [message] to the top with it as the preview,
  /// without reading the whole SMS store again (that made the open chat
  /// stutter on every new message). Unknown senders still reload.
  void _onNewMessage(Message message) {
    final conversations = _conversations;
    final index =
        conversations?.indexWhere((c) => c.address == message.address) ?? -1;
    if (conversations == null || index < 0) {
      _load();
      return;
    }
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

  Future<void> _load() async {
    final conversations = await widget.repository.conversations();
    if (!mounted) return;
    setState(() => _conversations = conversations);
  }

  Future<void> _open(Message latest) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          repository: widget.repository,
          address: latest.address,
          contactName: latest.contactName,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.inboxTitle)),
      body: _body(strings),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _compose,
        icon: const Icon(Icons.edit, size: 28),
        label: Text(strings.newMessage),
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
      return const Center(child: CircularProgressIndicator());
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
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Avatar(contactName: latest.contactName),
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
