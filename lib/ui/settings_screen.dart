import 'package:flutter/material.dart';

import '../filter/protection_mode.dart';
import 'about_screen.dart';
import 'mode_screen.dart';
import 'pin_gate.dart';
import 'strings.dart';
import 'theme.dart';
import 'trusted_list_screen.dart';
import 'widgets.dart';

/// The app's settings: one large row for each. Opens with the PIN.
class SettingsScreen extends StatelessWidget {
  /// Creates the screen.
  const SettingsScreen({super.key});

  /// Shows the screen over the current one.
  static void open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final modeStore = ModeScope.maybeOf(context);
    final pinStore = PinScope.maybeOf(context);
    final settings = Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            LargeTitleHeader(title: strings.settings, showBack: true),
            Expanded(
              child: ListView(
                children: [
                  if (modeStore != null) ...[
                    _SettingRow(
                      icon: Icons.shield,
                      label: strings.modeSetting,
                      onTap: () => _changeMode(context, modeStore),
                    ),
                    const Divider(height: 1),
                  ],
                  _SettingRow(
                    icon: Icons.verified_user,
                    label: strings.trustedList,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TrustedListScreen(),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  _SettingRow(
                    icon: Icons.info,
                    label: strings.about,
                    onTap: () => AboutScreen.open(context),
                  ),
                  const Divider(height: 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (pinStore == null) return settings;
    return PinGate(store: pinStore, title: strings.settings, child: settings);
  }

  Future<void> _changeMode(
    BuildContext context,
    ProtectionModeStore store,
  ) async {
    final navigator = Navigator.of(context);
    final settings = ModalRoute.of(context);
    final current = await store.read();
    // Not on top of the PIN, if the user left the app meanwhile.
    if (!navigator.mounted || settings?.isCurrent == false) return;
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (context) => ModeScreen(
          store: store,
          current: current,
          onChosen: (_) {
            // Its own screen and not the top one: that is the PIN, if the
            // user left the app while the choice was being saved.
            final route = ModalRoute.of(context);
            if (route == null || !route.isActive) return;
            if (route.isCurrent) {
              navigator.pop();
            } else {
              navigator.removeRoute(route);
            }
          },
        ),
      ),
    );
  }
}

/// One setting: an icon, its name, and an arrow. Opens it when tapped.
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TappableRow(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Icon(icon, size: kFieldIconSize, color: kPrimaryColor),
          const SizedBox(width: 16),
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.titleMedium),
          ),
          const Icon(
            Icons.chevron_right,
            size: kFieldIconSize,
            color: kQuietTextColor,
          ),
        ],
      ),
    ),
  );
}
