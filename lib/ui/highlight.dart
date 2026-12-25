import 'package:flutter/material.dart';

import 'theme.dart';

/// Yellow behind searched text.
const Color kSearchHighlightColor = Color(0xFFFFD54F);

/// Thick frame around the search result being shown.
const Color kSearchCurrentColor = Color(0xFFE65100);

/// Searched text: black and bold on yellow, readable on any bubble colour.
const TextStyle kSearchMarkStyle = TextStyle(
  backgroundColor: kSearchHighlightColor,
  color: kTextColor,
  fontWeight: FontWeight.bold,
);

/// [text] with every match of [query] (ignoring case) in [kSearchMarkStyle],
/// or null when there is nothing to mark. An emoji is marked whole, even when
/// only a part of it matches, so 👍🏽 is not split into 👍 and a skin tone.
TextSpan? highlightSpan(String text, String? query) {
  final needle = query?.trim().toLowerCase() ?? '';
  final lower = text.toLowerCase();
  // Lower-casing keeps positions for Hebrew, Arabic and English; if it does
  // not (rare letters), show the text without marks.
  if (needle.isEmpty || lower.length != text.length) return null;
  if (!lower.contains(needle)) return null;
  final spans = <TextSpan>[];
  var start = 0;
  while (true) {
    final match = lower.indexOf(needle, start);
    if (match < 0) break;
    final marked = CharacterRange.at(text, match, match + needle.length);
    final found = marked.stringBeforeLength;
    if (found > start) {
      spans.add(TextSpan(text: text.substring(start, found)));
    }
    final end = found + marked.current.length;
    spans.add(
      TextSpan(text: text.substring(found, end), style: kSearchMarkStyle),
    );
    start = end;
  }
  if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
  return TextSpan(children: spans);
}

/// A piece of [text] that shows the first match of [query] even when the
/// match is far into a long message: text before it is cut to "…". Short
/// messages, which fit in the result's lines anyway, stay whole.
String snippetAround(
  String text,
  String query, {
  int before = 40,
  int shortLength = 90,
}) {
  final at = text.toLowerCase().indexOf(query.trim().toLowerCase());
  if (text.length <= shortLength || at <= before) return text;
  var start = at - before;
  // Start at a word, not in the middle of one.
  final space = text.indexOf(' ', start);
  if (space >= 0 && space < at) {
    start = space + 1;
  } else {
    // No space to start at: at least do not cut an emoji in half.
    start = CharacterRange.at(text, start).stringBeforeLength;
  }
  return '…${text.substring(start)}';
}
