import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<ProcessResult> evaluate(List<String> args) =>
      Process.run('dart', ['tool/evaluate_filter.dart', ...args]);

  test(
    'reports internally consistent metrics for the project corpus',
    () async {
      final result = await evaluate([]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final output = result.stdout as String;
      final counts = RegExp(
        r'TP=(\d+) TN=(\d+) FP=(\d+) FN=(\d+)',
      ).firstMatch(output)!;
      final [tp, tn, fp, fn] = [
        for (var i = 1; i <= 4; i++) int.parse(counts[i]!),
      ];
      String percent(int n, int d) => '${(100 * n / d).toStringAsFixed(1)}%';
      expect(
        output,
        contains('Accuracy: ${percent(tp + tn, tp + tn + fp + fn)}'),
      );
      expect(output, contains('Precision: ${percent(tp, tp + fp)}'));
      expect(output, contains('Recall: ${percent(tp, tp + fn)}'));
      expect(output, contains('False negatives: $fn/'));
      expect(output, contains('False blocks: $fp/'));
    },
  );

  test(
    'reads labelled tab-separated rows and deduplicates exact repeats',
    () async {
      final dataset =
          jsonDecode(await File('test/data/sms_dataset.json').readAsString())
              as List<dynamic>;
      final ham = dataset.firstWhere((row) => row['expected'] == 'safe') as Map;
      final spam =
          dataset.firstWhere((row) => row['expected'] != 'safe') as Map;
      String singleLine(Map row) =>
          (row['body'] as String).replaceAll('\n', ' ');
      final dir = await Directory.systemTemp.createTemp('scamurai_eval');
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/messages').writeAsString(
        'ham\t${singleLine(ham)}\nspam\t${singleLine(spam)}\nham\t${singleLine(ham)}\n',
      );
      final result = await evaluate(['--uci', file.path]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final output = result.stdout as String;
      expect(output, contains('(2 messages)'));
      expect(output, contains('Exact duplicate labelled rows removed: 1'));
      expect(output, contains('External spam benchmark'));
      expect(output, isNot(contains(singleLine(ham))));
    },
  );

  test('rejects a malformed row without printing its content', () async {
    final dir = await Directory.systemTemp.createTemp('scamurai_eval');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File(
      '${dir.path}/messages',
    ).writeAsString('invalid row');
    final result = await evaluate(['--uci', file.path]);
    expect(result.exitCode, 1);
    expect(result.stderr, contains('invalid UCI row 1'));
    expect(result.stderr, isNot(contains('invalid row')));
  });
}
