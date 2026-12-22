// Runs the three design directions of issue #134 on a phone or emulator:
//   flutter run -t tool/design/main.dart
// Not part of the app: nothing in lib/ imports this folder.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:safesms/ui/app.dart';

import 'directions.dart';
import 'samples.dart';

void main() => runApp(const DesignApp());

/// Lists every direction in both languages; tapping one opens its inbox.
class DesignApp extends StatelessWidget {
  /// Creates the app.
  const DesignApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: Direction.sunflower.theme(),
    home: Builder(
      builder: (context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              for (final direction in Direction.values)
                for (final language in ['he', 'ar'])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DesignPreview(
                            direction: direction,
                            languageCode: language,
                          ),
                        ),
                      ),
                      child: Text('${direction.name} $language'),
                    ),
                  ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One direction in one language, starting at the inbox.
class DesignPreview extends StatelessWidget {
  /// Creates the preview.
  const DesignPreview({
    super.key,
    required this.direction,
    required this.languageCode,
    this.fontFallback,
  });

  /// The look.
  final Direction direction;

  /// `he` or `ar`.
  final String languageCode;

  /// See [Direction.theme].
  final List<String>? fontFallback;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: Locale(languageCode),
    supportedLocales: supportedLanguages,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: direction.theme(fontFallback: fontFallback),
    home: DesignInbox(
      direction: direction,
      messages: designSamples(languageCode),
    ),
  );
}
