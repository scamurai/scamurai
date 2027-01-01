import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../guardian/guardian.dart';
import '../guardian/guardian_question.dart';
import 'guardian_screens.dart';
import 'guardian_settings.dart';
import 'strings.dart';

/// The "ask my guardian" button under a hidden message. Takes no room without
/// a guardian, and when there is no text to ask about.
class AskGuardian extends StatefulWidget {
  /// Creates the button for a message that says [body].
  const AskGuardian({super.key, required this.body});

  /// The text of the message. Its sender stays out of this on purpose, so it
  /// cannot be sent by mistake.
  final String body;

  @override
  State<AskGuardian> createState() => _AskGuardianState();
}

class _AskGuardianState extends State<AskGuardian> {
  GuardianController? _controller;
  Contact? _guardian;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = GuardianScope.maybeOf(context)?.controller;
    if (controller == _controller) return;
    _controller = controller;
    _load();
  }

  Future<void> _load() async {
    final guardian = await _controller?.read();
    if (mounted) setState(() => _guardian = guardian);
  }

  Future<void> _ask(GuardianController controller, Contact guardian) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _GuardianQuestion(
          controller: controller,
          guardian: guardian,
          body: widget.body,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final guardian = _guardian;
    if (controller == null || guardian == null || widget.body.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: AskGuardianButton(
        guardian: guardian,
        onPressed: () => _ask(controller, guardian),
      ),
    );
  }
}

/// Shows the SMS, and sends it to [guardian] after a yes.
class _GuardianQuestion extends StatefulWidget {
  const _GuardianQuestion({
    required this.controller,
    required this.guardian,
    required this.body,
  });

  final GuardianController controller;
  final Contact guardian;
  final String body;

  @override
  State<_GuardianQuestion> createState() => _GuardianQuestionState();
}

class _GuardianQuestionState extends State<_GuardianQuestion> {
  bool _busy = false;
  String? _error;

  Future<void> _yes() async {
    final strings = Strings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.ask(widget.guardian, widget.body);
    } on Object catch (e) {
      // Without the error's text, which can hold the number.
      debugPrint('SafeSMS: asking the guardian failed: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = strings.sendFailed;
      });
      showTop(context);
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text(strings.askGuardianDone(widget.guardian.name))),
    );
    if (mounted) closeOwnScreen(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Leaving now would look like a cancel, but the SMS is on its way.
    canPop: !_busy,
    child: AskGuardianScreen(
      guardian: widget.guardian,
      text: guardianQuestion(widget.body),
      onYes: _busy ? null : _yes,
      error: _error,
    ),
  );
}
