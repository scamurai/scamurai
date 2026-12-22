import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/widgets.dart';

/// Shows [child] right-to-left, as in Hebrew, with the app's theme.
Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: buildSafeSmsTheme(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  ),
);

/// Every piece of text under [finder] is at least [kMinTextSize].
void _expectLargeText(WidgetTester tester, Finder finder) {
  for (final text in tester.widgetList<Text>(
    find.descendant(of: finder, matching: find.byType(Text)),
  )) {
    expect(
      text.style?.fontSize,
      greaterThanOrEqualTo(kMinTextSize),
      reason: '"${text.data}" is too small',
    );
  }
}

void main() {
  const labels = {
    TrustLevel.knownContact: ('איש קשר מוכר', 'جهة اتصال معروفة'),
    TrustLevel.trustedSender: ('שולח מהימן', 'مرسل موثوق'),
    TrustLevel.checked: ('נבדק', 'تم الفحص'),
    TrustLevel.unknownSender: ('שולח לא מוכר', 'مرسل غير معروف'),
  };

  for (final level in TrustLevel.values) {
    final (hebrew, arabic) = labels[level]!;
    for (final (locale, text) in [('he', hebrew), ('ar', arabic)]) {
      testWidgets('the ${level.name} label in $locale is one whole, readable '
          'line, also with the largest text', (tester) async {
        final handle = tester.ensureSemantics();
        for (final scale in [1.0, 2.0]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: buildSafeSmsTheme(),
              locale: Locale(locale),
              supportedLocales: supportedLanguages,
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: Center(
                    child: SizedBox(width: 180, child: TrustLabel(level)),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(text), findsOneWidget);
          expect(tester.takeException(), isNull);
          final box = tester.getRect(find.byType(TrustLabel));
          final words = tester.getRect(find.text(text));
          expect(words.left, greaterThanOrEqualTo(box.left - 0.01));
          expect(words.right, lessThanOrEqualTo(box.right + 0.01));
          _expectLargeText(tester, find.byType(TrustLabel));
        }
        expect(find.bySemanticsLabel(text), findsOneWidget);
        handle.dispose();
      });
    }
  }

  testWidgets('each trust label has its own icon and a readable colour, and '
      'only trusted senders are blue', (tester) async {
    final icons = <IconData?>{};
    for (final level in TrustLevel.values) {
      await _pump(tester, TrustLabel(level));
      final icon = tester.widget<Icon>(find.byType(Icon));
      icons.add(icon.icon);
      final trusted =
          level == TrustLevel.knownContact || level == TrustLevel.trustedSender;
      expect(icon.color == kTrustedColor, trusted, reason: level.name);
      // Worked out from the colours, not from the picture: computers smooth a
      // label that was made smaller differently. Rows are white.
      final words = tester.widget<Text>(find.byType(Text)).style!.color!;
      expect(words, icon.color, reason: level.name);
      final contrast = 1.05 / (words.computeLuminance() + 0.05);
      expect(contrast, greaterThanOrEqualTo(4.5), reason: level.name);
    }
    expect(icons, hasLength(TrustLevel.values.length));
  });

  for (final tone in BannerTone.values) {
    testWidgets('a ${tone.name} banner is large, readable and announced', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, MessageBanner(message: 'לא ניתן להמשיך', tone: tone));
      _expectLargeText(tester, find.byType(MessageBanner));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      expect(
        tester.getSemantics(find.text('לא ניתן להמשיך')),
        matchesSemantics(label: 'לא ניתן להמשיך', isLiveRegion: true),
      );
      handle.dispose();
    });
  }

  testWidgets('an empty state is large and readable, and its icon is '
      'not read aloud', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const EmptyState(icon: Icons.forum_outlined, message: 'אין הודעות'),
    );
    _expectLargeText(tester, find.byType(EmptyState));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    expect(find.bySemanticsLabel('אין הודעות'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a section heading is a header for a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, const SectionHeading('שיחות'));
    _expectLargeText(tester, find.byType(SectionHeading));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    expect(
      tester.getSemantics(find.text('שיחות')),
      matchesSemantics(label: 'שיחות', isHeader: true),
    );
    handle.dispose();
  });
}
