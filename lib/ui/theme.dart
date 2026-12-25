import 'package:flutter/material.dart';

/// Smallest text size used anywhere in the app (the sprint asks for 20pt+).
const double kMinTextSize = 20;

/// Size of normal reading text, such as a message body.
const double kBodyTextSize = 22;

/// Near-black used for text on light backgrounds.
const Color kTextColor = Color(0xFF101014);

/// Quieter text, such as times and message previews: 6.6:1 on white.
const Color kQuietTextColor = Color(0xFF5C5C64);

/// The app's blue: buttons, sent messages and links (white text on it is
/// 6:1, AA).
const Color kPrimaryColor = Color(0xFF0A5BD8);

/// The "Known contact" label: the same blue as everything that is safe to
/// tap, so the app has one colour to look for.
const Color kTrustedColor = kPrimaryColor;

/// Light grey background of incoming message bubbles.
const Color kIncomingBubbleColor = Color(0xFFE8E8ED);

/// The time under an incoming message, on [kIncomingBubbleColor]: 7:1.
const Color kIncomingTimeColor = Color(0xFF4A4A52);

/// Edge of the reply box: easy to find, 3.5:1 on white.
const Color kReplyBorderColor = Color(0xFF8A8A93);

/// Errors and "not sent": dark red, 7.3:1 on white and 6.4:1 on
/// [kErrorBackgroundColor]. Always shown with an icon or words, never by
/// colour alone.
const Color kErrorColor = Color(0xFFB00020);

/// Light red behind an error banner.
const Color kErrorBackgroundColor = Color(0xFFFDECEE);

/// Light blue behind an information banner.
const Color kInfoBackgroundColor = Color(0xFFE7EFFC);

/// Behind the headings that split search results into groups.
const Color kSectionHeadingColor = Color(0xFFE3E8F2);

/// Text typed into the large "to: name or number" field.
const double kLargeInputTextSize = 26;

/// The icon inside a text field, such as the magnifier.
const double kFieldIconSize = 30;

/// A contact's picture in the "new message" list, a little smaller than in
/// the inbox.
const double kSmallAvatarSize = 52;

/// The picture at the top of a first-run screen.
const double kHeroIconSize = 120;

/// Height of the one big button on a first-run screen.
const double kHeroButtonHeight = 88;

/// Text size of the one big button on a first-run screen.
const double kHeroButtonTextSize = 30;

/// Thin lines between list rows and round the edge of floating panels.
const Color kHairlineColor = Color(0xFFD5D6DE);

/// The soft shadow under everything that floats over the list.
const List<BoxShadow> kFloatShadow = [
  BoxShadow(color: Color(0x1F1B2440), blurRadius: 20, offset: Offset(0, 6)),
  BoxShadow(color: Color(0x141B2440), blurRadius: 3, offset: Offset(0, 1)),
];

/// Corner radius of buttons and the reply box: fully round at 64 high.
const double kButtonRadius = 34;

/// The SafeSMS theme, "Floating" (#134): a white page with a large title,
/// near-black text, the blue of a familiar messaging app, every text style
/// at least [kMinTextSize], and large touch targets.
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
    headlineMedium: TextStyle(fontSize: 34, fontWeight: FontWeight.bold),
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
    // No coloured bar: the title sits on the white page, as in the inbox.
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: kTextColor,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 72,
      titleTextStyle: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.bold,
        color: kTextColor,
      ),
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(Icons.arrow_back, size: 32),
    ),
    dividerTheme: const DividerThemeData(color: kHairlineColor, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 64),
        // The space above and below shows when large text takes two lines.
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kButtonRadius),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kPrimaryColor,
      foregroundColor: Colors.white,
      extendedTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      extendedSizeConstraints: BoxConstraints(minHeight: 64),
      shape: StadiumBorder(),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      // Darker than the default outline (4.46:1 on white, which
      // Accessibility Scanner flags): 7.4:1, easier to see for seniors.
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        borderSide: BorderSide(color: Color(0xFF555555), width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        borderSide: BorderSide(color: kPrimaryColor, width: 3),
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
