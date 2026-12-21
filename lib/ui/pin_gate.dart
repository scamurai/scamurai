import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../setup/pin_store.dart';
import 'strings.dart';
import 'widgets.dart';

/// Shows [child] only after the right PIN. The first time, the user chooses
/// the PIN. It asks again each time the screen is opened.
///
/// For any screen that needs the PIN: the settings, and the messages blocked
/// as scam.
class PinGate extends StatefulWidget {
  /// Protects [child]. [title] is the title of the screen being opened.
  const PinGate({
    super.key,
    required this.store,
    required this.title,
    required this.child,
  });

  /// Keeps the PIN.
  final PinStore store;

  /// Shown above the PIN field.
  final String title;

  /// The protected screen.
  final Widget child;

  @override
  State<PinGate> createState() => _PinGateState();
}

enum _Step { loading, choose, repeat, enter, open }

class _PinGateState extends State<PinGate> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  _Step _step = _Step.loading;
  String _chosen = '';
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var isSet = true;
    try {
      isSet = await widget.store.isSet();
    } on Object catch (e) {
      // Ask for a PIN rather than let anyone choose a new one.
      debugPrint('SafeSMS: reading the PIN failed: $e');
    }
    if (mounted) setState(() => _step = isSet ? _Step.enter : _Step.choose);
  }

  Future<void> _submit() async {
    if (_busy) return;
    final strings = Strings.of(context);
    final pin = _text.text;
    if (!PinStore.isValid(pin)) {
      _show(_step, strings.pinTooShort);
      return;
    }
    switch (_step) {
      case _Step.choose:
        _chosen = pin;
        _show(_Step.repeat, null);
      case _Step.repeat when pin != _chosen:
        _show(_Step.choose, strings.pinMismatch);
      case _Step.repeat || _Step.enter:
        await _useStore(pin, strings);
      case _Step.loading || _Step.open:
        break;
    }
  }

  Future<void> _useStore(String pin, Strings strings) async {
    final step = _step;
    setState(() => _busy = true);
    var next = step;
    String? error;
    try {
      if (step == _Step.repeat) {
        await widget.store.set(pin);
        next = _Step.open;
      } else {
        switch (await widget.store.check(pin)) {
          case PinCheck.correct:
            next = _Step.open;
          case PinCheck.wrong:
            error = strings.pinWrong;
          case PinCheck.locked:
            error = strings.pinLocked;
        }
      }
    } on Object catch (e) {
      debugPrint('SafeSMS: using the PIN failed: $e');
      error = strings.pinFailed;
    }
    if (!mounted) return;
    _busy = false;
    _show(next, error);
  }

  void _show(_Step step, String? error) {
    _text.clear();
    setState(() {
      _step = step;
      _error = error;
    });
    if (step != _Step.open) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    if (_step == _Step.open) return widget.child;
    final strings = Strings.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _step == _Step.loading
          ? const LoadingIndicator()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    switch (_step) {
                      _Step.choose => strings.pinChoose,
                      _Step.repeat => strings.pinRepeat,
                      _ => strings.pinEnter,
                    },
                    style: text.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (_step == _Step.choose) ...[
                    const SizedBox(height: 16),
                    Text(strings.pinChooseNote, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 24),
                  // The key keeps the field, and its open keyboard, when the
                  // texts above it change with the step.
                  TextField(
                    key: const ValueKey('pin'),
                    controller: _text,
                    focusNode: _focus,
                    autofocus: true,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(PinStore.length),
                    ],
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.center,
                    style: text.headlineLarge,
                    decoration: InputDecoration(labelText: strings.pinField),
                    // Keeps the keyboard open for the next step.
                    onEditingComplete: () {},
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_error case final error?) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        style: text.bodyLarge?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(strings.pinContinue),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Gives every screen the app's one [PinStore].
class PinScope extends InheritedWidget {
  /// Provides [store] to [child].
  const PinScope({super.key, required this.store, required super.child});

  /// The store, or null when the app runs without one (sample data).
  final PinStore? store;

  /// The store for [context], or null.
  static PinStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PinScope>()?.store;

  @override
  bool updateShouldNotify(PinScope old) => old.store != store;
}
