import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../setup/pin_store.dart';
import 'strings.dart';
import 'widgets.dart';

/// Shows [child] only after the right PIN. The first time, the user chooses
/// the PIN. It asks again each time the screen is opened, and when the app
/// comes back from the background.
///
/// For any screen that needs the PIN: the settings, and the messages blocked
/// as scam. The screens opened from [child] are covered as well.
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

class _PinGateState extends State<PinGate> with WidgetsBindingObserver {
  bool _open = false;

  /// True while the PIN is asked for on top of the open screens.
  bool _covered = false;

  /// The route this screen is in, to close it with everything over it.
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Not already when "inactive": the app is then still on the screen, for
    // example behind one of Android's own dialogs.
    if (state == AppLifecycleState.paused) _cover();
  }

  /// Asks for the PIN on top of everything that is open. What is under it
  /// stays as it was, so the user goes on where they stopped.
  ///
  /// Only the right PIN removes it. A screen under it that finishes its work
  /// late, and then closes "the top screen", would remove it as well; it is
  /// then put back at once.
  Future<void> _cover() async {
    final route = _route;
    if (!_open || _covered || route == null || !route.isActive) return;
    _covered = true;
    final navigator = Navigator.of(context);
    var opened = false;
    while (!opened && route.isActive && navigator.mounted) {
      await navigator.push(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => PopScope(
            canPop: false,
            // Back without the PIN leaves the protected screens.
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              navigator
                ..popUntil((other) => other == route)
                ..pop();
            },
            child: _PinScreen(
              store: widget.store,
              title: widget.title,
              onOpen: () {
                opened = true;
                navigator.pop();
              },
            ),
          ),
        ),
      );
    }
    _covered = false;
  }

  @override
  Widget build(BuildContext context) => _open
      ? widget.child
      : _PinScreen(
          store: widget.store,
          title: widget.title,
          onOpen: () => setState(() => _open = true),
        );
}

/// Asks for the PIN, or lets the user choose one when there is none.
class _PinScreen extends StatefulWidget {
  const _PinScreen({
    required this.store,
    required this.title,
    required this.onOpen,
  });

  final PinStore store;
  final String title;

  /// Called once, after the right PIN.
  final VoidCallback onOpen;

  @override
  State<_PinScreen> createState() => _PinScreenState();
}

enum _Step { loading, choose, repeat, enter }

class _PinScreenState extends State<_PinScreen> with WidgetsBindingObserver {
  final _text = TextEditingController();
  final _focus = FocusNode();
  _Step _step = _Step.loading;
  String _chosen = '';
  String? _error;
  bool _busy = false;

  /// Whether the app was in the background since the PIN was entered.
  bool _left = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _left = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      case _Step.loading:
        break;
    }
  }

  Future<void> _useStore(String pin, Strings strings) async {
    final step = _step;
    setState(() => _busy = true);
    _left = false;
    var open = false;
    String? error;
    try {
      if (step == _Step.repeat) {
        await widget.store.set(pin);
        open = true;
      } else {
        switch (await widget.store.check(pin)) {
          case PinCheck.correct:
            open = true;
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
    if (open && !_left) {
      widget.onOpen();
      return;
    }
    _busy = false;
    // The user left while the PIN was being checked: ask for it again, since
    // someone else may be holding the phone now.
    _show(open ? _Step.enter : step, error);
  }

  void _show(_Step step, String? error) {
    _text.clear();
    setState(() {
      _step = step;
      _error = error;
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            LargeTitleHeader(title: widget.title, showBack: true),
            Expanded(
              child: _step == _Step.loading
                  ? const LoadingIndicator()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: _form(strings, text),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(Strings strings, TextTheme text) => Column(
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
      const SizedBox(height: 16),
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
        MessageBanner(message: error, tone: BannerTone.error),
      ],
      // Under the field: above it, the open keyboard of a small phone would
      // push the instruction out of view.
      if (_step == _Step.choose) ...[
        const SizedBox(height: 16),
        Text(strings.pinChooseNote, textAlign: TextAlign.center),
      ],
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(strings.pinContinue),
      ),
    ],
  );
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
