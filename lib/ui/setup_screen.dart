import 'package:flutter/material.dart';

import '../setup/default_sms_role.dart';
import 'about_screen.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// First-run screen: one sentence of explanation and one big button that
/// makes SafeSMS the default SMS app. `HomeGate` finishes the setup.
class SetupScreen extends StatefulWidget {
  /// Creates the screen. [onDone] runs once SafeSMS holds the role.
  const SetupScreen({super.key, required this.role, required this.onDone});

  /// The platform side.
  final DefaultSmsRole role;

  /// Called after the role is granted.
  final VoidCallback onDone;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  bool _busy = false;
  bool _refused = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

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
      // The gate asks for the other permissions and cleans up; the button
      // stays greyed out until it swaps this screen for the inbox.
      widget.onDone();
      return;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _refused = true;
      });
      // On a small phone the settings link starts below the screen, where
      // nobody would look for it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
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
            controller: _scroll,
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
        const ExcludeSemantics(
          child: Icon(Icons.shield, size: kHeroIconSize, color: kPrimaryColor),
        ),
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
          MessageBanner(message: strings.setupRefused, tone: BannerTone.error),
          // Keeps the banner off the button when the screen is short.
          const SizedBox(height: 24),
        ],
        const Spacer(),
        HeroButton(
          label: strings.setupButton,
          onPressed: _busy ? null : _start,
        ),
        if (_refused)
          TextButton(
            onPressed: widget.role.openSettings,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                strings.setupOpenSettings,
                style: const TextStyle(
                  fontSize: kBodyTextSize,
                  color: kPrimaryColor,
                  decoration: TextDecoration.underline,
                  decorationColor: kPrimaryColor,
                ),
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
