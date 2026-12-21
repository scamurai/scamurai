# Design directions (T-13.2, #134)

Three looks for the inbox and the conversation, built as real Flutter screens in [`tool/design/`](../tool/design/). Each picture shows Hebrew, then Arabic. All people and messages are made up.

All three use the phone's own fonts, text of at least 20, and the existing "Known contact" label.

## 1. Sunflower

Close to today's app. Every button that does something is yellow, so there is one colour to look for.

![Sunflower](design/sunflower.png)

## 2. Cards

One large card per conversation. The card's edge is green for a known contact and grey for anyone else, beside the written label.

![Cards](design/cards.png)

## 3. Letters

No bubbles. Every message uses the full width, in larger text (24), headed by who wrote it.

![Letters](design/letters.png)

## Run them

On a phone or emulator:

```bash
flutter run -t tool/design/main.dart
```

Search and "new message" are drawn but do nothing; only the look is being chosen.

`test/design/directions_test.dart` checks text size, contrast, tap size and labels in both languages. To save new screenshots, give it a folder of fonts named `<family>-<weight>.ttf` (Roboto, MaterialIcons, Noto Sans Hebrew, Noto Naskh Arabic, Noto Color Emoji):

```bash
DESIGN_FONTS=<fonts> DESIGN_SHOTS=<output> flutter test test/design
```
