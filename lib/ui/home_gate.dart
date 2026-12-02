import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import '../setup/default_sms_role.dart';
import '../sms/message_repository.dart';
import 'inbox_screen.dart';
import 'notification_taps.dart';
import 'setup_screen.dart';

/// Shows the setup screen until SafeSMS is the default SMS app, then the
/// inbox. Checks again whenever the app comes back to the foreground, in
/// case the user picked another SMS app in the phone's settings.
class HomeGate extends StatefulWidget {
  /// Creates the gate.
  const HomeGate({
    super.key,
    required this.role,
    required this.repository,
    required this.contacts,
    this.notificationTaps,
  });

  /// Whether SafeSMS is the default SMS app.
  final DefaultSmsRole role;

  /// Passed on to the inbox.
  final MessageRepository repository;

  /// Passed on to the inbox.
  final ContactsRepository contacts;

  /// Passed on to the inbox.
  final NotificationTaps? notificationTaps;

  @override
  State<HomeGate> createState() => _HomeGateState();
}

class _HomeGateState extends State<HomeGate> with WidgetsBindingObserver {
  bool? _held;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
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

  Future<void> _check() async {
    final held = await widget.role.isHeld();
    if (mounted && held != _held) setState(() => _held = held);
  }

  @override
  Widget build(BuildContext context) {
    return switch (_held) {
      null => const Scaffold(body: Center(child: CircularProgressIndicator())),
      false => SetupScreen(
        role: widget.role,
        onDone: () => setState(() => _held = true),
      ),
      true => InboxScreen(
        repository: widget.repository,
        contacts: widget.contacts,
        notificationTaps: widget.notificationTaps,
      ),
    };
  }
}
