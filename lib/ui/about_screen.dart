import 'package:flutter/material.dart';

import 'strings.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static void open(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AboutScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(strings.about)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(Strings.appName, style: text.headlineMedium),
            const SizedBox(height: 16),
            Text(
              '© 2026 Technion Research and Development Foundation Ltd.',
              style: text.bodyLarge,
              textDirection: TextDirection.ltr,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: Strings.appName,
              ),
              child: Text(
                MaterialLocalizations.of(context).viewLicensesButtonLabel,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
