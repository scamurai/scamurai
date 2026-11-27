import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../sms/message_repository.dart';
import 'conversation_screen.dart';
import 'strings.dart';
import 'theme.dart';

/// New message. The top field searches saved contacts by name or number as
/// the user types (the whole list shows before typing); tapping a contact
/// picks it. A typed number works too. After sending, the screen is
/// replaced by the conversation.
class ComposeScreen extends StatefulWidget {
  /// Creates the screen.
  const ComposeScreen({
    super.key,
    required this.repository,
    required this.contacts,
  });

  /// Where the message is sent through.
  final MessageRepository repository;

  /// Where contacts are searched.
  final ContactsRepository contacts;

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _query = TextEditingController();
  List<Contact> _results = const [];
  Contact? _selected;
  bool _missingRecipient = false;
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

  void _onQueryChanged(String query) {
    if (_missingRecipient) setState(() => _missingRecipient = false);
    _search(query);
  }

  void _pick(Contact contact) {
    setState(() {
      _selected = contact;
      _missingRecipient = false;
    });
  }

  void _clear() {
    _query.clear();
    setState(() => _selected = null);
    _search('');
  }

  /// The number to send to: the picked contact's, or a typed number.
  String? _recipient() {
    final selected = _selected;
    if (selected != null) return selected.number;
    final typed = _query.text.replaceAll(RegExp(r'[\s\-()]'), '');
    return RegExp(r'^\+?[0-9]{3,}$').hasMatch(typed) ? typed : null;
  }

  Future<void> _send(String text) async {
    final address = _recipient();
    if (address == null) {
      setState(() => _missingRecipient = true);
      throw StateError('No recipient');
    }
    await widget.repository.send(address, text);
    if (!mounted) return;
    // Not awaited: this screen is gone once the conversation replaces it.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          repository: widget.repository,
          address: address,
          contactName: _selected?.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.newMessage)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: _recipientField(strings),
            ),
            Expanded(child: _resultList(strings)),
            const Divider(height: 1),
            ReplyBox(onSend: _send),
          ],
        ),
      ),
    );
  }

  Widget _recipientField(Strings strings) {
    final selected = _selected;
    if (selected != null) {
      return _SelectedContact(contact: selected, onClear: _clear);
    }
    final error = _missingRecipient ? strings.numberMissing : null;
    return TextField(
      controller: _query,
      autofocus: true,
      style: const TextStyle(fontSize: 26),
      onChanged: _onQueryChanged,
      decoration: InputDecoration(
        labelText: strings.toNumber,
        labelStyle: const TextStyle(fontSize: kBodyTextSize),
        prefixIcon: const Icon(Icons.search, size: 30),
        errorText: error,
        errorStyle: const TextStyle(fontSize: kMinTextSize),
      ),
    );
  }

  Widget _resultList(Strings strings) {
    if (_selected != null) return const SizedBox.shrink();
    if (_results.isEmpty && _query.text.trim().isNotEmpty) {
      return Center(child: Text(strings.noContactsFound));
    }
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) => _ContactTile(
        contact: _results[index],
        onTap: () => _pick(_results[index]),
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
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: _ContactRow(contact: contact),
      ),
    );
  }
}

class _SelectedContact extends StatelessWidget {
  const _SelectedContact({required this.contact, required this.onClear});

  final Contact contact;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: kPrimaryColor, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Expanded(child: _ContactRow(contact: contact)),
            IconButton(
              onPressed: onClear,
              iconSize: 32,
              icon: const Icon(Icons.close),
              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
            ),
          ],
        ),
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
        CircleAvatar(
          radius: 26,
          backgroundColor: kPrimaryColor,
          foregroundColor: Colors.white,
          child: Text(
            initial,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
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
