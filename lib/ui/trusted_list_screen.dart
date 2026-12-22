import 'package:flutter/material.dart';

import '../filter/whitelist.dart';
import 'format.dart';
import 'strings.dart';
import 'theme.dart';
import 'trust_sender_bar.dart';
import 'whitelist_scope.dart';
import 'widgets.dart';

/// The senders and websites the user trusts, with a field to add each kind
/// and a button to remove each one.
class TrustedListScreen extends StatelessWidget {
  /// Creates the screen.
  const TrustedListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final controller = WhitelistScope.maybeOf(context);
    final personal = controller?.whitelist?.personal;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            LargeTitleHeader(title: strings.trustedList, showBack: true),
            Expanded(
              child: controller == null || personal == null
                  ? const LoadingIndicator()
                  : _sections(strings, controller, personal),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sections(
    Strings strings,
    WhitelistController controller,
    PersonalWhitelist personal,
  ) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      Text(strings.trustExplanation),
      const SizedBox(height: 24),
      _TrustedSection(
        title: strings.trustedSenders,
        empty: strings.noTrustedSenders,
        hint: strings.addSenderHint,
        refused: strings.senderRefused,
        entries: personal.senders,
        onAdd: controller.addSender,
        onRemove: controller.removeSender,
      ),
      const SizedBox(height: 32),
      _TrustedSection(
        title: strings.trustedWebsites,
        empty: strings.noTrustedWebsites,
        hint: strings.addWebsiteHint,
        refused: strings.websiteRefused,
        entries: personal.websites,
        onAdd: controller.addWebsite,
        onRemove: controller.removeWebsite,
        isAddress: true,
      ),
    ],
  );
}

/// One kind of entry: its heading, the entries, and the field that adds one.
class _TrustedSection extends StatefulWidget {
  const _TrustedSection({
    required this.title,
    required this.empty,
    required this.hint,
    required this.refused,
    required this.entries,
    required this.onAdd,
    required this.onRemove,
    this.isAddress = false,
  });

  final String title;

  /// Shown when there are no [entries].
  final String empty;

  final String hint;

  /// Shown when [onAdd] answers false.
  final String refused;

  final List<String> entries;
  final Future<bool> Function(String) onAdd;
  final Future<void> Function(String) onRemove;

  /// Website addresses are typed and shown left-to-right.
  final bool isAddress;

  @override
  State<_TrustedSection> createState() => _TrustedSectionState();
}

class _TrustedSectionState extends State<_TrustedSection> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final strings = Strings.of(context);
    String? error;
    try {
      if (!await widget.onAdd(_text.text)) error = widget.refused;
    } on Object catch (e) {
      debugPrint('SafeSMS: adding to the whitelist failed: $e');
      error = strings.trustSaveFailed;
    }
    if (!mounted) return;
    if (error == null) _text.clear();
    setState(() => _error = error);
  }

  Future<void> _remove(String entry) async {
    final strings = Strings.of(context);
    final agreed = await askYesNo(
      context,
      question: strings.removeQuestion(entry),
      yes: strings.removeConfirm,
    );
    if (!agreed) return;
    String? error;
    try {
      await widget.onRemove(entry);
    } on Object catch (e) {
      debugPrint('SafeSMS: removing from the whitelist failed: $e');
      error = strings.trustSaveFailed;
    }
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.title,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        if (widget.entries.isEmpty) Text(widget.empty),
        for (final entry in widget.entries)
          Row(
            children: [
              Expanded(
                child: Text(
                  entry,
                  style: Theme.of(context).textTheme.titleMedium,
                  textDirection: widget.isAddress || isPhoneNumber(entry)
                      ? TextDirection.ltr
                      : null,
                  textAlign: TextAlign.right,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 36),
                tooltip: strings.removeTrusted(entry),
                constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
                onPressed: () => _remove(entry),
              ),
            ],
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          textDirection: widget.isAddress ? TextDirection.ltr : null,
          keyboardType: widget.isAddress ? TextInputType.url : null,
          autocorrect: false,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintMaxLines: 2,
            errorText: _error,
            errorMaxLines: 4,
            errorStyle: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: kErrorColor),
          ),
          onSubmitted: (_) => _add(),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _add, child: Text(strings.addTrusted)),
      ],
    );
  }
}
