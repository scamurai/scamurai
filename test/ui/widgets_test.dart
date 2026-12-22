import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
