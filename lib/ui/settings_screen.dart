import 'package:flutter/material.dart';

import 'about_screen.dart';
import 'strings.dart';
import 'theme.dart';
import 'trusted_list_screen.dart';
import 'widgets.dart';

/// The app's settings: one large row for each.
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
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            LargeTitleHeader(title: strings.settings, showBack: true),
            Expanded(
              child: ListView(
                children: [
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
