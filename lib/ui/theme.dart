import 'package:flutter/material.dart';

/// Smallest text size used anywhere in the app (the sprint asks for 20pt+).
const double kMinTextSize = 20;

/// Size of normal reading text, such as a message body.
const double kBodyTextSize = 22;

/// Near-black used for text on light backgrounds.
const Color kTextColor = Color(0xFF111111);

/// Strong blue for buttons and sent messages (white text on it is AAA).
const Color kPrimaryColor = Color(0xFF0B3D91);

/// Dark green for the "Known contact" label.
const Color kTrustedColor = Color(0xFF0B6B2E);

/// Light grey background of incoming message bubbles.
const Color kIncomingBubbleColor = Color(0xFFECECEC);

/// The SafeSMS theme: white background, near-black text, every text style at
/// least [kMinTextSize], and large touch targets.
ThemeData buildSafeSmsTheme() {
  final base = ColorScheme.fromSeed(seedColor: kPrimaryColor);
  final scheme = base.copyWith(
    primary: kPrimaryColor,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: kTextColor,
  );

  const textTheme = TextTheme(
    displayLarge: TextStyle(fontSize: 40, fontWeight: FontWeight.bold),
    displayMedium: TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
    displaySmall: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
    headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
    headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
    headlineSmall: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
    titleLarge: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
    titleMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
    titleSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
    bodyLarge: TextStyle(fontSize: kBodyTextSize, height: 1.35),
    bodyMedium: TextStyle(fontSize: kBodyTextSize, height: 1.35),
    bodySmall: TextStyle(fontSize: kMinTextSize, height: 1.3),
    labelLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
    labelMedium: TextStyle(fontSize: kMinTextSize),
    labelSmall: TextStyle(fontSize: kMinTextSize),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    textTheme: textTheme.apply(bodyColor: kTextColor, displayColor: kTextColor),
    appBarTheme: const AppBarTheme(
      backgroundColor: kPrimaryColor,
      foregroundColor: Colors.white,
      centerTitle: true,
      toolbarHeight: 72,
      titleTextStyle: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: Color(0xFF9E9E9E),
      thickness: 1,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 64),
        textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kPrimaryColor,
      foregroundColor: Colors.white,
      extendedTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      extendedSizeConstraints: BoxConstraints(minHeight: 64),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      // Darker than the default outline (4.46:1 on white, which
      // Accessibility Scanner flags): 7.4:1, easier to see for seniors.
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: Color(0xFF555555), width: 1.5),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: TextStyle(fontSize: kBodyTextSize, color: Color(0xFF555555)),
      labelStyle: TextStyle(fontSize: kBodyTextSize),
      // A label that floats above its field is drawn at 75% of its style,
      // so ask for more to keep it at the minimum size on screen.
      floatingLabelStyle: TextStyle(fontSize: kMinTextSize / 0.75),
    ),
  );
}
