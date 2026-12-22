# Design directions (T-13.2, #134)

Three looks for the inbox and the conversation, built as real Flutter screens in [`tool/design/`](../tool/design/). Each picture shows Hebrew, then Arabic. All people and messages are made up.

**Chosen by Dev D: 2, Floating.** It keeps Sunflower's flat list and replaces an earlier version of this direction, which put each conversation on its own card. #135 builds it into the shared theme.

All three use the phone's own fonts, text of at least 20, and the existing "Known contact" label.

## 1. Sunflower

Close to today's app. Every button that does something is yellow, so there is one colour to look for.

![Sunflower](design/sunflower.png)

## 2. Floating (chosen)

A plain list on white with a large title, and frosted buttons that float over it. The colours are the blue and grey of a familiar messaging app. Search is at the top left, and "new message" and "send" are on the right. "Send" appears only once something is written (third picture in each language). In a conversation, the sender's picture and name float at the top, and the messages scroll under them.

![Floating](design/floating.png)

## 3. Letters

No bubbles. Every message uses the full width, in larger text (24), headed by who wrote it.

![Letters](design/letters.png)

## Run them

On a phone or emulator:

```bash
flutter run -t tool/design/main.dart
```

Search and "new message" are drawn but do nothing; only the look is being chosen.

`test/design/directions_test.dart` checks text size, contrast, tap size and labels in both languages. It checks the inbox rows' colours one by one, because Flutter's own contrast check skips a row that is read as one label. It also opens a conversation longer than the screen and checks that nothing covers its oldest message. To save new screenshots, give it a folder of fonts named `<family>-<weight>.ttf` (Roboto, MaterialIcons, Noto Sans Hebrew, Noto Naskh Arabic, Noto Color Emoji):

```bash
DESIGN_FONTS=<fonts> DESIGN_SHOTS=<output> flutter test test/design
```

This saves one picture per screen. The pictures above are several of those joined side by side by hand.
