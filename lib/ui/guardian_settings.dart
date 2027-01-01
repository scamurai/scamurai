import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../guardian/guardian.dart';
import 'guardian_screens.dart';
import 'strings.dart';
import 'widgets.dart';

/// Gives every screen the guardian, and the contacts to pick one from.
class GuardianScope extends InheritedWidget {
  /// Provides [controller] and [contacts] to [child].
  const GuardianScope({
    super.key,
    required this.controller,
    required this.contacts,
    required super.child,
  });

  /// Names and removes the guardian; null hides everything about it.
  final GuardianController? controller;

  /// The phone's contacts.
  final ContactsRepository contacts;

  /// The scope for [context], or null without one.
  static GuardianScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GuardianScope>();

  @override
  bool updateShouldNotify(GuardianScope old) =>
      controller != old.controller || contacts != old.contacts;
}

/// The guardian setting: picks one contact, asks before anything is sent, and
/// lets the user stop at any time. Opened from the settings, behind the PIN.
/// The layout is in `guardian_screens.dart`.
class GuardianSettings extends StatefulWidget {
  /// Creates the screen.
  const GuardianSettings({
    super.key,
    required this.controller,
    required this.contacts,
  });

  /// Names and removes the guardian.
  final GuardianController controller;

  /// Where the guardian is picked from.
  final ContactsRepository contacts;

  @override
  State<GuardianSettings> createState() => _GuardianSettingsState();
}

class _GuardianSettingsState extends State<GuardianSettings> {
  bool _loading = true;
  Contact? _guardian;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final guardian = await widget.controller.read();
    if (!mounted) return;
    setState(() {
      _guardian = guardian;
      _loading = false;
    });
  }

  Future<void> _ask(Contact contact) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _GuardianQuestion(controller: widget.controller, contact: contact),
      ),
    );
    await _load();
  }

  Future<void> _remove() async {
    final failed = Strings.of(context).guardianFailed;
    String? error;
    try {
      await widget.controller.remove();
    } on Object catch (e) {
      debugPrint('SafeSMS: removing the guardian failed: ${e.runtimeType}');
      error = failed;
    }
    if (!mounted) return;
    setState(() => _error = error);
    if (error != null) showTop(context);
    await _load();
  }

  @override
  Widget build(BuildContext context) => _loading
      ? const Scaffold(body: LoadingIndicator())
      : GuardianScreen(
          guardian: _guardian,
          contacts: widget.contacts,
          onPicked: _ask,
          onRemove: _remove,
          error: _error,
        );
}

/// Scrolls the screen of [context] to its top, where an error is shown. The
/// button that failed is at the bottom, so the user would not see it.
void showTop(BuildContext context) {
  final scroll = PrimaryScrollController.maybeOf(context);
  if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
}

/// Closes the screen of [context] and not the top one: that is the PIN, if the
/// user left the app while an SMS was being sent.
void closeOwnScreen(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return;
  final navigator = Navigator.of(context);
  if (route.isCurrent) {
    navigator.pop();
  } else {
    navigator.removeRoute(route);
  }
}

/// Asks about [contact], and names them after a yes.
class _GuardianQuestion extends StatefulWidget {
  const _GuardianQuestion({required this.controller, required this.contact});

  final GuardianController controller;
  final Contact contact;

  @override
  State<_GuardianQuestion> createState() => _GuardianQuestionState();
}

class _GuardianQuestionState extends State<_GuardianQuestion> {
  bool _busy = false;
  String? _error;

  Future<void> _yes() async {
    final strings = Strings.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.name(
        widget.contact,
        firstSms: strings.guardianFirstSms,
        language: Localizations.localeOf(context).languageCode,
      );
    } on Object catch (e) {
      // Without the error's text, which can hold the number.
      debugPrint('SafeSMS: naming the guardian failed: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = strings.guardianFailed;
      });
      showTop(context);
      return;
    }
    if (!mounted) return;
    closeOwnScreen(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Leaving now would look like a cancel, but the SMS is on its way.
    canPop: !_busy,
    child: GuardianConfirmScreen(
      guardian: widget.contact,
      onYes: _busy ? null : _yes,
      error: _error,
    ),
  );
}
