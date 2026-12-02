import 'dart:convert';
import 'dart:io';

import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';

/// Run from the repository root: dart tool/evaluate_filter.dart [dataset.json].
/// This reports classification only; it cannot prove phone timing or no leaks.
void main(List<String> args) {
  if (args.length > 1 || (args.isNotEmpty && args.first.startsWith('-'))) {
    stderr.writeln('Usage: dart tool/evaluate_filter.dart [dataset.json]');
    exitCode = 64;
    return;
  }
  try {
    final path = args.isEmpty ? 'test/data/sms_dataset.json' : args.single;
    final filter = RulesSmsFilter.fromJson(
      File(RulesSmsFilter.rulesAsset).readAsStringSync(),
      File(RulesSmsFilter.blocklistAsset).readAsStringSync(),
    );
    final entries = jsonDecode(File(path).readAsStringSync()) as List;
    final misses = <String>[];
    final falseBlocks = <String>[];
    var safe = 0;
    var unsafe = 0;
    var exactMatches = 0;
    final ids = <String>{};
    var hasExamples = false;
    for (final value in entries) {
      final row = value as Map<String, dynamic>;
      final id = row['id'] as String;
      if (id.trim().isEmpty || !ids.add(id)) {
        throw FormatException('Missing or duplicate id: $id');
      }
      final expected = Verdict.values.byName(row['expected'] as String);
      final source = row['source'] as String;
      hasExamples |=
          id.startsWith('example-') ||
          source.toLowerCase().contains('made-up') ||
          source.toLowerCase().contains('synthetic');
      final result = filter.decide(
        Sms(
          sender: row['sender'] as String,
          body: row['body'] as String,
          // The dataset has no timestamp; rules must not depend on the clock.
          timestamp: DateTime.utc(2026, 11, 27),
          isContact: row['isContact'] as bool,
        ),
      );
      if (result == expected) exactMatches++;
      if (expected == Verdict.safe) {
        safe++;
        if (result != Verdict.safe) falseBlocks.add(id);
      } else {
        unsafe++;
        if (result == Verdict.safe) misses.add(id);
      }
    }

    stdout.writeln('Dataset: $path (${entries.length} messages)');
    stdout.writeln(
      'Unsafe blocked: ${unsafe - misses.length}/$unsafe '
      '(${_percent(unsafe - misses.length, unsafe)})',
    );
    stdout.writeln(
      'Safe passed: ${safe - falseBlocks.length}/$safe '
      '(${_percent(safe - falseBlocks.length, safe)})',
    );
    stdout.writeln(
      'False blocks: ${falseBlocks.length}/$safe '
      '(${_percent(falseBlocks.length, safe)})',
    );
    stdout.writeln('Exact verdict matches: $exactMatches/${entries.length}');
    stdout.writeln('Missed unsafe IDs: ${_ids(misses)}');
    stdout.writeln('False-blocked safe IDs: ${_ids(falseBlocks)}');
    if (hasExamples || unsafe < 20 || safe < 20) {
      stdout.writeln(
        'Sprint 0 accuracy NOT VERIFIED: need 20 real scam + 20 real safe '
        'messages; synthetic examples do not establish accuracy.',
      );
    } else {
      final passed =
          (unsafe - misses.length) / unsafe >= 0.9 && falseBlocks.isEmpty;
      stdout.writeln(
        'Sprint 0 numeric accuracy targets: ${passed ? 'PASS' : 'FAIL'} '
        '(>=90% unsafe blocked, no safe messages blocked).',
      );
      stdout.writeln(
        'Confirm dataset labels and real-message sources manually.',
      );
    }
    stdout.writeln(
      'Phone timing and leak checks require separate device tests.',
    );
  } on Object catch (error) {
    stderr.writeln('Evaluation failed: $error');
    exitCode = 1;
  }
}

String _percent(int count, int total) =>
    total == 0 ? 'n/a' : '${(100 * count / total).toStringAsFixed(1)}%';

String _ids(List<String> ids) => ids.isEmpty ? 'none' : ids.join(', ');
