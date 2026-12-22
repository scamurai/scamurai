// Checks every design direction of issue #134 against the senior rules, and
// saves screenshots when DESIGN_SHOTS and DESIGN_FONTS name folders:
//   DESIGN_FONTS=<fonts> DESIGN_SHOTS=<out> flutter test test/design
// DESIGN_FONTS holds <family>-Regular.ttf files; see docs/design-directions.md.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/app.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/widgets.dart';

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

/// The contrast ratio of two opaque colours, as WCAG defines it.
double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
}

/// Checks the colour of every text and icon in the inbox rows on the page.
/// [textContrastGuideline] skips them: a screen reader hears a whole row as
/// one label, and the guideline finds no single text with that label.
void _checkRowContrast(Direction direction) {
  final texts = find.descendant(
    of: find.byType(TappableRow),
    matching: find.byType(RichText),
  );
  var checked = 0;
  for (final element in texts.evaluate()) {
    // The picture's letter is decorative and sits on its own colour.
    if (element.findAncestorWidgetOfExactType<ExcludeSemantics>() case final e?
        when e.excluding) {
      continue;
    }
    final span = (element.widget as RichText).text;
    expect(
      _contrast(span.style!.color!, direction.palette.page),
      greaterThanOrEqualTo(4.5),
      reason: '${direction.name}: "${span.toPlainText()}"',
    );
    checked++;
  }
  // Name, time and preview of each of the five conversations.
  expect(checked, greaterThanOrEqualTo(15));
}

/// Opens a conversation longer than the screen in [direction], scrolls to
/// its oldest message and checks that nothing covers any part of it.
Future<void> _checkOldestMessage(
  WidgetTester tester,
  Direction direction,
  String language,
) async {
  final sample = designSamples(language).first;
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      supportedLocales: supportedLanguages,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: direction.theme(),
      home: DesignConversation(
        direction: direction,
        messages: [
          for (var i = 0; i < 30; i++)
            Message(
              id: 'long-$i',
              address: sample.address,
              body: 'message $i',
              timestamp: sample.timestamp.add(Duration(minutes: i)),
              isIncoming: i.isEven,
              contactName: sample.contactName,
            ),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
  final oldest = find.text('message 0');
  expect(oldest, findsNothing, reason: 'must be longer than the screen');
  final list = find.byType(ListView);
  for (var i = 0; i < 20; i++) {
    await tester.drag(list, const Offset(0, 400));
    await tester.pumpAndSettle();
  }
  expect(oldest, findsOneWidget);
  for (final at in [Alignment.topCenter, Alignment.center]) {
    expect(
      oldest.hitTestable(at: at),
      findsOneWidget,
      reason: '${direction.name}: the oldest message is covered at $at',
    );
  }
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
        _checkRowContrast(direction);

        await tester.tap(find.text(language == 'he' ? 'מיכל' : 'ميسون'));
        await tester.pumpAndSettle();
        await _checkScreen(tester, '${direction.name}-$language-conversation');
        // Nothing floating covers these few messages. The test below checks
        // a conversation longer than the screen.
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

      testWidgets('${direction.name} in $language: nothing covers the oldest '
          'message of a long conversation', (tester) async {
        tester.view
          ..physicalSize = const Size(412, 915)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _checkOldestMessage(tester, direction, language);
      });
    }
  }
}
