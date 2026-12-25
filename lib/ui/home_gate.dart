import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../filter/protection_mode.dart';
import '../setup/default_sms_role.dart';
import '../sms/message_repository.dart';
import 'inbox_screen.dart';
import 'mode_screen.dart';
import 'notification_taps.dart';
import 'setup_screen.dart';

/// Shows the setup screen until SafeSMS is the default SMS app, then the
/// inbox. Checks again whenever the app comes back to the foreground, in
/// case the user picked another SMS app in the phone's settings.
///
/// When SafeSMS becomes the default app (through the button or the phone's
/// settings) it asks for contacts and notifications, then removes the scams
/// already on the phone. The user then chooses a protection mode, once, and
/// only then sees the inbox.
class HomeGate extends StatefulWidget {
  /// Creates the gate.
  const HomeGate({
    super.key,
    required this.role,
    required this.repository,
    required this.contacts,
    this.notificationTaps,
    this.modeStore,
  });

  /// Whether SafeSMS is the default SMS app.
  final DefaultSmsRole role;

  /// Passed on to the inbox.
  final MessageRepository repository;

  /// Passed on to the inbox.
  final ContactsRepository contacts;

  /// Passed on to the inbox.
  final NotificationTaps? notificationTaps;

  /// Keeps the protection mode; null skips the choice (tests).
  final ProtectionModeStore? modeStore;

  @override
  State<HomeGate> createState() => _HomeGateState();
}

class _HomeGateState extends State<HomeGate> with WidgetsBindingObserver {
  bool? _held;
  bool _finishing = false;

  /// Whether the user still has to choose a mode; null until it is read.
  bool? _asksMode;

  /// Changes when a cleanup removed messages, so the inbox reads them again.
  int _cleanups = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
    _readMode();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _readMode() async {
    final store = widget.modeStore;
    final asks = store != null && await store.read() == null;
    if (mounted) setState(() => _asksMode = asks);
  }

  Future<void> _check() async {
    final held = await widget.role.isHeld();
    if (!mounted || held == _held) return;
    if (held && _held == false) return _finishSetup();
    setState(() => _held = held);
    // Already the default app at launch: the role may have been given in the
    // phone's settings, so clean up behind the inbox. Does nothing when all
    // messages were already checked with the current rules.
    if (held) await _clean();
  }

  /// The role was just granted. Contacts come first: a saved contact's
  /// message is always safe, so the cleanup must be able to see contacts.
  Future<void> _finishSetup() async {
    // Coming back from Android's dialog also runs [_check]; finish once.
    if (_finishing) return;
    _finishing = true;
    try {
      // Refusing these still leaves a working app (no names, no sound).
      await widget.role.requestPermissions();
    } on Object catch (e) {
      debugPrint('SafeSMS: asking for permissions failed: $e');
    }
    await _clean();
    _finishing = false;
    if (mounted) setState(() => _held = true);
  }

  Future<void> _clean() async {
    try {
      final removed = await widget.role.cleanExisting();
      if (removed > 0 && mounted) setState(() => _cleanups++);
    } on Object catch (e) {
      debugPrint('SafeSMS: the setup cleanup failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return switch (_held) {
      true when _asksMode ?? false => ModeScreen(
        store: widget.modeStore!,
        onChosen: (_) => setState(() => _asksMode = false),
      ),
      true when _asksMode == null => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      null => const Scaffold(body: Center(child: CircularProgressIndicator())),
      false => SetupScreen(role: widget.role, onDone: _finishSetup),
      true => InboxScreen(
        key: ValueKey(_cleanups),
        repository: widget.repository,
        contacts: widget.contacts,
        notificationTaps: widget.notificationTaps,
      ),
    };
  }
}
