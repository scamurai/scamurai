import 'package:flutter/material.dart';

import '../sms/message_repository.dart';
import 'conversation_screen.dart';
import 'strings.dart';
import 'theme.dart';

/// New message: a phone number field and the reply box. After sending, it
/// is replaced by the conversation with that number.
class ComposeScreen extends StatefulWidget {
  /// Creates the screen on [repository].
  const ComposeScreen({super.key, required this.repository});

  /// Where the message is sent through.
  final MessageRepository repository;

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _number = TextEditingController();
  bool _missingNumber = false;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final address = _number.text.replaceAll(RegExp(r'[\s\-]'), '');
    if (address.isEmpty) {
      setState(() => _missingNumber = true);
      throw StateError('No number');
    }
    await widget.repository.send(address, text);
    if (!mounted) return;
    // Not awaited: this screen is gone once the conversation replaces it.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            ConversationScreen(repository: widget.repository, address: address),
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
              child: TextField(
                controller: _number,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                autofocus: true,
                style: const TextStyle(fontSize: 26),
                onChanged: (_) {
                  if (_missingNumber) setState(() => _missingNumber = false);
                },
                decoration: InputDecoration(
                  labelText: strings.toNumber,
                  labelStyle: const TextStyle(fontSize: kBodyTextSize),
                  errorText: _missingNumber ? strings.numberMissing : null,
                  errorStyle: const TextStyle(fontSize: kMinTextSize),
                ),
              ),
            ),
            const Spacer(),
            const Divider(height: 1),
            ReplyBox(onSend: _send),
          ],
        ),
      ),
    );
  }
}
