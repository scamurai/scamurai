import 'dart:convert';
import 'dart:io';

import 'package:safesms/filter/organisation_links.dart';
import 'package:safesms/filter/rules_sms_filter.dart';
import 'package:safesms/filter/sms_filter.dart';
import 'package:safesms/filter/whitelist.dart';

/// Evaluates the offline filter. Device timing and leakage use device_test.dart.
void main(List<String> args) {
  final uci = args.length == 2 && args.first == '--uci';
  if (!uci &&
      (args.length > 1 || (args.isNotEmpty && args.first.startsWith('-')))) {
    stderr.writeln(
      'Usage: dart tool/evaluate_filter.dart [dataset.json | --uci SMSSpamCollection]',
    );
    exitCode = 64;
    return;
  }

  try {
    final path = args.isEmpty ? 'test/data/sms_dataset.json' : args.last;
    final filter = RulesSmsFilter.fromJson(
      File(RulesSmsFilter.rulesAsset).readAsStringSync(),
      File(RulesSmsFilter.blocklistAsset).readAsStringSync(),
      organisations: OrganisationLinks.fromJson(
        File(OrganisationLinks.namesAsset).readAsStringSync(),
        File(BundledWhitelist.websitesAsset).readAsStringSync(),
      ),
    );
    final dataset = uci ? _readUci(path) : _readProjectDataset(path);
    final misses = <String>[];
    final falseBlocks = <String>[];
    var safe = 0;
    var unsafe = 0;
    var exactMatches = 0;
    for (final entry in dataset.entries) {
      final result = filter.decide(entry.sms);
      if (result == entry.expected) exactMatches++;
      if (entry.expected == Verdict.safe) {
        safe++;
        if (result != Verdict.safe) falseBlocks.add(entry.id);
      } else {
        unsafe++;
        if (result == Verdict.safe) misses.add(entry.id);
      }
    }

    final tp = unsafe - misses.length;
    final tn = safe - falseBlocks.length;
    final fp = falseBlocks.length;
    final fn = misses.length;
    final total = dataset.entries.length;

    stdout.writeln('Dataset: $path ($total messages)');
    if (uci) {
      stdout.writeln(
        'Exact duplicate labelled rows removed: ${dataset.duplicates}',
      );
      stdout.writeln('Positive label: UCI spam. Negative label: UCI ham.');
    }
    stdout.writeln('Unsafe blocked: $tp/$unsafe (${_percent(tp, unsafe)})');
    stdout.writeln('Safe passed: $tn/$safe (${_percent(tn, safe)})');
    stdout.writeln('Accuracy: ${_percent(tp + tn, total)}');
    stdout.writeln('Precision: ${_percent(tp, tp + fp)}');
    stdout.writeln('Recall: ${_percent(tp, unsafe)}');
    stdout.writeln('Confusion matrix: TP=$tp TN=$tn FP=$fp FN=$fn');
    stdout.writeln('False blocks: $fp/$safe (${_percent(fp, safe)})');
    stdout.writeln('False negatives: $fn/$unsafe (${_percent(fn, unsafe)})');
    if (!uci) stdout.writeln('Exact verdict matches: $exactMatches/$total');
    stdout.writeln('Missed unsafe IDs: ${_ids(misses)}');
    stdout.writeln('False-blocked safe IDs: ${_ids(falseBlocks)}');
    if (uci) {
      stdout.writeln(
        'External spam benchmark. Sprint 0 targets are evaluated on the project corpus.',
      );
    } else if (dataset.hasExamples || unsafe < 20 || safe < 20) {
      stdout.writeln(
        'Sprint 0 accuracy NOT VERIFIED: need 20 real scam + 20 real safe '
        'messages; synthetic examples do not establish accuracy.',
      );
    } else {
      final passed = tp / unsafe >= 0.9 && falseBlocks.isEmpty;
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
  } on FileSystemException {
    stderr.writeln(
      'Evaluation failed: could not read the dataset or filter assets.',
    );
    exitCode = 1;
  } on FormatException catch (error) {
    stderr.writeln('Evaluation failed: ${error.message}');
    exitCode = 1;
  } on Object {
    stderr.writeln('Evaluation failed: invalid dataset or filter assets.');
    exitCode = 1;
  }
}

typedef _Entry = ({String id, Sms sms, Verdict expected});
typedef _Dataset = ({List<_Entry> entries, bool hasExamples, int duplicates});

final _timestamp = DateTime.utc(2026, 11, 27);

_Dataset _readProjectDataset(String path) {
  final text = File(path).readAsStringSync();
  final List<Object?> rows;
  try {
    rows = (jsonDecode(text) as List).cast<Object?>();
  } on FormatException {
    throw const FormatException('expected a valid JSON dataset');
  }
  final ids = <String>{};
  final entries = <_Entry>[];
  var hasExamples = false;
  for (final value in rows) {
    final row = value as Map<String, dynamic>;
    final id = row['id'] as String;
    if (id.trim().isEmpty || !ids.add(id)) {
      throw const FormatException('missing or duplicate project dataset ID');
    }
    final source = (row['source'] as String).toLowerCase();
    hasExamples |=
        id.startsWith('example-') ||
        source.contains('made-up') ||
        source.contains('synthetic');
    entries.add((
      id: id,
      sms: Sms(
        sender: row['sender'] as String,
        body: row['body'] as String,
        timestamp: _timestamp,
        isContact: row['isContact'] as bool,
      ),
      expected: Verdict.values.byName(row['expected'] as String),
    ));
  }
  return (entries: entries, hasExamples: hasExamples, duplicates: 0);
}

_Dataset _readUci(String path) {
  final entries = <_Entry>[];
  final seen = <String>{};
  var duplicates = 0;
  final lines = File(path).readAsLinesSync();
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    if (line.isEmpty) continue;
    final separator = line.indexOf('\t');
    final label = separator < 0 ? '' : line.substring(0, separator);
    if ((label != 'ham' && label != 'spam') ||
        line.substring(separator + 1).trim().isEmpty) {
      throw FormatException('invalid UCI row ${index + 1}');
    }
    if (!seen.add(line)) {
      duplicates++;
      continue;
    }
    entries.add((
      id: 'uci-${index + 1}',
      sms: Sms(
        sender: '',
        body: line.substring(separator + 1),
        timestamp: _timestamp,
        isContact: false,
      ),
      expected: label == 'ham' ? Verdict.safe : Verdict.suspicious,
    ));
  }
  if (entries.isEmpty) throw const FormatException('no UCI messages found');
  return (entries: entries, hasExamples: false, duplicates: duplicates);
}

String _percent(int count, int total) =>
    total == 0 ? 'n/a' : '${(100 * count / total).toStringAsFixed(1)}%';

String _ids(List<String> ids) {
  if (ids.isEmpty) return 'none';
  const maxShown = 25;
  final shown = ids.take(maxShown).join(', ');
  return ids.length <= maxShown
      ? shown
      : '$shown (+${ids.length - maxShown} more)';
}
