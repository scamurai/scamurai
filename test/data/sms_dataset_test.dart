import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safesms/filter/sms_filter.dart';

/// Guards the shared dataset format (see test/data/README.md).
void main() {
  test('sms_dataset.json entries follow the agreed format', () {
    final entries =
        jsonDecode(File('test/data/sms_dataset.json').readAsStringSync())
            as List<dynamic>;
    final verdicts = Verdict.values.map((v) => v.name).toSet();
    final ids = <String>{};

    for (final e in entries.cast<Map<String, dynamic>>()) {
      expect(e['id'], isA<String>());
      expect(
        ids.add(e['id'] as String),
        isTrue,
        reason: 'duplicate ${e['id']}',
      );
      expect(e['sender'], isA<String>(), reason: '${e['id']}.sender');
      expect(e['body'], isA<String>(), reason: '${e['id']}.body');
      expect(e['isContact'], isA<bool>(), reason: '${e['id']}.isContact');
      expect(verdicts, contains(e['expected']), reason: '${e['id']}.expected');
      expect(e['source'], isA<String>(), reason: '${e['id']}.source');
    }
  });
}
