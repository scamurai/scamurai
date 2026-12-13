import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../sms/message_repository.dart';
import 'conversation_screen.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// New message. The top field searches saved contacts by name or number as
/// the user types (the whole list shows before typing). Tapping a contact,
/// or "write to" a typed number, replaces this screen with that
/// conversation, where the message is written.
class ComposeScreen extends StatefulWidget {
  /// Creates the screen.
  const ComposeScreen({
    super.key,
    required this.repository,
    required this.contacts,
  });

  /// Passed on to the conversation.
  final MessageRepository repository;

  /// Where contacts are searched.
  final ContactsRepository contacts;

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _query = TextEditingController();
  List<Contact> _results = const [];
  int _searchId = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    final id = ++_searchId;
    final results = await widget.contacts.search(query);
    // Ignore answers to older searches that arrive late.
    if (!mounted || id != _searchId) return;
    setState(() => _results = results);
  }

  /// The typed text as a phone number, or null if it is not one.
  String? _typedNumber() {
    final typed = _query.text.replaceAll(RegExp(r'[\s\-()]'), '');
    return RegExp(r'^\+?[0-9]{3,}$').hasMatch(typed) ? typed : null;
  }

  /// Replaces this screen with the conversation with [number]; the reply
  /// box there is where the message is written.
  void _openConversation(String number, {String? name}) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          repository: widget.repository,
          address: number.replaceAll(RegExp(r'[\s\-()]'), ''),
          contactName: name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    // No reply box here: picking a contact or a number opens the
    // conversation, which has one. One place to write, nothing to confuse.
    return Scaffold(
      appBar: AppBar(title: Text(strings.newMessage)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: _searchField(strings),
            ),
            Expanded(child: _resultList(strings)),
          ],
        ),
      ),
    );
  }

  Widget _searchField(Strings strings) {
    return TextField(
      controller: _query,
      autofocus: true,
      style: const TextStyle(fontSize: 26),
      onChanged: (query) {
        setState(() {}); // Shows or hides the "write to this number" row.
        _search(query);
      },
      decoration: InputDecoration(
        labelText: strings.toNumber,
        prefixIcon: const Icon(Icons.search, size: 30),
      ),
    );
  }

  Widget _resultList(Strings strings) {
    final number = _typedNumber();
    if (_results.isEmpty && number == null && _query.text.trim().isNotEmpty) {
      return Center(child: Text(strings.noContactsFound));
    }
    final extra = number == null ? 0 : 1;
    return ListView.separated(
      itemCount: _results.length + extra,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        if (number != null && index == 0) {
          return _WriteToNumberTile(
            label: strings.writeTo,
            number: number,
            onTap: () => _openConversation(number),
          );
        }
        final contact = _results[index - extra];
        return _ContactTile(
          contact: contact,
          onTap: () => _openConversation(contact.number, name: contact.name),
        );
      },
    );
  }
}

/// "Write to 050…": opens the conversation with a typed number.
class _WriteToNumberTile extends StatelessWidget {
  const _WriteToNumberTile({
    required this.label,
    required this.number,
    required this.onTap,
  });

  final String label;
  final String number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TappableRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 26,
              backgroundColor: kPrimaryColor,
              foregroundColor: Colors.white,
              child: Icon(Icons.dialpad, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    number,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: kBodyTextSize),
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

class _ContactTile extends StatelessWidget {
  const _ContactTile({required this.contact, required this.onTap});

  final Contact contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TappableRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: _ContactRow(contact: contact),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final initial = contact.name.isEmpty ? '?' : contact.name.characters.first;
    return Row(
      children: [
        // Decorative: the name next to it already says who it is.
        ExcludeSemantics(
          child: CircleAvatar(
            radius: 26,
            backgroundColor: kPrimaryColor,
            foregroundColor: Colors.white,
            child: Text(
              initial,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                contact.name,
                style: Theme.of(context).textTheme.titleMedium,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                contact.number,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: kMinTextSize),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
