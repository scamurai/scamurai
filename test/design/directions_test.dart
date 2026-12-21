// Checks every design direction of issue #134 against the senior rules, and
// saves screenshots when DESIGN_SHOTS and DESIGN_FONTS name folders:
//   DESIGN_FONTS=<fonts> DESIGN_SHOTS=<out> flutter test test/design
// DESIGN_FONTS holds <family>-Regular.ttf files; see docs/design-directions.md.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';

import '../../tool/design/directions.dart';
import '../../tool/design/main.dart';
import '../../tool/design/samples.dart';

final _shots = Platform.environment['DESIGN_SHOTS'];
final _fonts = Platform.environment['DESIGN_FONTS'];
final _fallback = <String>[];

Future<void> _loadFonts(String folder) async {
  final families = <String, FontLoader>{};
  for (final file in Directory(folder).listSync().whereType<File>()) {
    final family = file.uri.pathSegments.last.split('-').first;
    families
        .putIfAbsent(family, () => FontLoader(family))
        .addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  for (final loader in families.values) {
    await loader.load();
  }
  _fallback.addAll(families.keys);
}

Future<void> _checkScreen(WidgetTester tester, String name) async {
  for (final element in find.byType(RichText).evaluate()) {
    (element.widget as RichText).text.visitChildren((span) {
      final size = span.style?.fontSize;
      final isIcon = span.style?.fontFamily == 'MaterialIcons';
      if (size != null && !isIcon) {
        expect(size, greaterThanOrEqualTo(kMinTextSize), reason: '$span');
      }
      return true;
    });
  }
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

  final folder = _shots;
  if (folder == null) return;
  // Tests draw shadows as solid black unless told otherwise.
  debugDisableShadows = false;
  for (final view in RendererBinding.instance.renderViews) {
    void repaint(RenderObject object) {
      object
        ..markNeedsPaint()
        ..visitChildren(repaint);
    }

    repaint(view);
  }
  await tester.pump();
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

void main() {
  setUpAll(() async {
    final fonts = _fonts;
    if (fonts != null) await _loadFonts(fonts);
  });

  for (final direction in Direction.values) {
    for (final language in ['he', 'ar']) {
      testWidgets('${direction.name} in $language is readable and sends', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(412, 915)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          RepaintBoundary(
            key: const ValueKey('shot'),
            child: DesignPreview(
              direction: direction,
              languageCode: language,
              fontFallback: _fallback.isEmpty ? null : _fallback,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _checkScreen(tester, '${direction.name}-$language-inbox');

        await tester.tap(find.text(language == 'he' ? 'מיכל' : 'ميسون'));
        await tester.pumpAndSettle();
        await _checkScreen(tester, '${direction.name}-$language-conversation');
        // Nothing floating covers a message, not even the oldest one.
        for (final m in designSamples(language).take(4)) {
          expect(find.text(m.body).hitTestable(), findsOneWidget);
        }

        final reply = language == 'he' ? 'בסדר' : 'حسنًا';
        final send = find.text(Strings.forLanguage(language).send);
        // The chosen look shows "send" only when there is text to send.
        final hidesSend = direction == Direction.floating;
        if (hidesSend) {
          expect(send, findsNothing);
          await tester.enterText(find.byType(TextField), '   ');
          await tester.pumpAndSettle();
          expect(send, findsNothing);
        }
        await tester.enterText(find.byType(TextField), reply);
        await tester.pumpAndSettle();
        if (hidesSend) {
          await _checkScreen(tester, '${direction.name}-$language-writing');
        }
        await tester.tap(send);
        await tester.pumpAndSettle();
        if (hidesSend) expect(send, findsNothing);
        expect(find.text(reply), findsOneWidget);
        // Many seniors enlarge the text in the phone's settings.
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), reply);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  }
}
