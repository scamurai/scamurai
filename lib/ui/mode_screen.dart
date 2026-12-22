import 'package:flutter/material.dart';

import '../filter/protection_mode.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// Asks how the user wants to be protected: two equal large buttons, each
/// with what it does under it. Nothing is chosen for the user.
///
/// Part of setup, and opened again from the settings to change the choice.
class ModeScreen extends StatefulWidget {
  /// Creates the screen. [onChosen] runs after the choice is saved in
  /// [store]. [current] is marked, if the user chose before.
  const ModeScreen({
    super.key,
    required this.store,
    required this.onChosen,
    this.current,
  });

  /// Where the choice is kept.
  final ProtectionModeStore store;

  /// Called with the saved choice.
  final ValueChanged<ProtectionMode> onChosen;

  /// The choice until now, or null during setup.
  final ProtectionMode? current;

  @override
  State<ModeScreen> createState() => _ModeScreenState();
}

class _ModeScreenState extends State<ModeScreen> with WidgetsBindingObserver {
  bool _saving = false;

  /// False when strict mode would not work. Read again when the user comes
  /// back, maybe from the phone's settings.
  bool _contactsAllowed = true;

  /// The choice that could not be saved, to say so under its button.
  ProtectionMode? _failed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkContacts();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkContacts();
  }

  Future<void> _checkContacts() async {
    var allowed = true;
    try {
      allowed = await ModeScope.canReadContactsIn(context)?.call() ?? true;
    } on Object catch (e) {
      debugPrint('SafeSMS: asking about the contacts failed: $e');
    }
    if (mounted) setState(() => _contactsAllowed = allowed);
  }

  Future<void> _choose(ProtectionMode mode) async {
    setState(() {
      _saving = true;
      _failed = null;
    });
    try {
      await widget.store.write(mode);
    } on Object catch (e) {
      debugPrint('SafeSMS: saving the protection mode failed: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = mode;
        });
      }
      return;
    }
    if (mounted) widget.onChosen(mode);
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (widget.current != null)
              LargeTitleHeader(title: strings.modeSetting, showBack: true),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      strings.modeQuestion,
                      style: text.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _choice(ProtectionMode.strict, strings.modeStrict),
                  if (_failed == ProtectionMode.strict) _failure(strings),
                  const SizedBox(height: 12),
                  Text(strings.modeStrictNote),
                  if (!_contactsAllowed) ...[
                    const SizedBox(height: 12),
                    MessageBanner(message: strings.modeStrictNoContacts),
                  ],
                  const SizedBox(height: 32),
                  _choice(ProtectionMode.filter, strings.modeFilter),
                  if (_failed == ProtectionMode.filter) _failure(strings),
                  const SizedBox(height: 12),
                  Text(strings.modeFilterNote),
                  const SizedBox(height: 12),
                  Text(strings.modeFilterNumbers),
                  if (widget.current == null) ...[
                    const SizedBox(height: 24),
                    Text(strings.modeChangeLater, textAlign: TextAlign.center),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _failure(Strings strings) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: MessageBanner(
      message: strings.modeSaveFailed,
      tone: BannerTone.error,
    ),
  );

  Widget _choice(ProtectionMode mode, String label) {
    final isCurrent = mode == widget.current;
    return Semantics(
      selected: isCurrent,
      child: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(96)),
        onPressed: _saving ? null : () => _choose(mode),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isCurrent) ...[
              const Icon(Icons.check_circle, size: kFieldIconSize),
              const SizedBox(width: 12),
            ],
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}

/// Gives the screens the store of the protection mode, and what strict mode
/// needs to work.
class ModeScope extends InheritedWidget {
  /// Provides [store] to [child].
  const ModeScope({
    super.key,
    required this.store,
    this.canReadContacts,
    required super.child,
  });

  /// The store, or null when the app runs without one (sample data).
  final ProtectionModeStore? store;

  /// Whether the app may read the contacts; null when it is not known.
  final Future<bool> Function()? canReadContacts;

  /// The store for [context], or null.
  static ProtectionModeStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ModeScope>()?.store;

  /// [canReadContacts] for [context], or null.
  static Future<bool> Function()? canReadContactsIn(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ModeScope>()?.canReadContacts;

  @override
  bool updateShouldNotify(ModeScope old) => old.store != store;
}
