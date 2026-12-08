import 'package:flutter/material.dart';

import '../setup/default_sms_role.dart';
import 'about_screen.dart';
import 'strings.dart';
import 'theme.dart';

/// First-run screen: one sentence of explanation and one big button that
/// makes SafeSMS the default SMS app, then asks for contacts and
/// notifications.
class SetupScreen extends StatefulWidget {
  /// Creates the screen. [onDone] runs once SafeSMS holds the role.
  const SetupScreen({super.key, required this.role, required this.onDone});

  /// The platform side.
  final DefaultSmsRole role;

  /// Called after the role is granted (other permissions may be refused).
  final VoidCallback onDone;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  bool _busy = false;
  bool _refused = false;

  Future<void> _start() async {
    setState(() => _busy = true);
    var granted = false;
    try {
      granted = await widget.role.request();
    } on Object catch (e) {
      // Treat an error like a "no": the button comes back with the
      // explanation and the settings link, instead of staying greyed out.
      debugPrint('SafeSMS: asking for the SMS role failed: $e');
    }
    if (granted) {
      try {
        // Refusing these still leaves a working app (no names, no sound).
        await widget.role.requestPermissions();
      } on Object catch (e) {
        debugPrint('SafeSMS: asking for permissions failed: $e');
      }
      widget.onDone();
      return;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _refused = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        // Scrolls only if the text is enlarged beyond the screen height.
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: IntrinsicHeight(child: _content(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final strings = Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        const Icon(Icons.shield, size: 120, color: kPrimaryColor),
        const SizedBox(height: 24),
        Text(
          strings.setupTitle,
          style: text.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Text(
          strings.setupExplanation,
          style: text.bodyLarge,
          textAlign: TextAlign.center,
        ),
        if (_refused) ...[
          const SizedBox(height: 16),
          Text(
            strings.setupRefused,
            style: text.bodyLarge?.copyWith(
              color: const Color(0xFFB00020),
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
        ],
        const Spacer(),
        SizedBox(
          height: 88,
          child: FilledButton(
            onPressed: _busy ? null : _start,
            child: Text(
              strings.setupButton,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        if (_refused)
          TextButton(
            onPressed: widget.role.openSettings,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                strings.setupOpenSettings,
                style: const TextStyle(fontSize: kBodyTextSize),
              ),
            ),
          ),
        TextButton(
          onPressed: () => AboutScreen.open(context),
          child: Text(
            strings.about,
            style: const TextStyle(fontSize: kMinTextSize),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
