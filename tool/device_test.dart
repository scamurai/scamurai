import 'dart:convert';
import 'dart:io';

/// Sprint 0 device test (F3, issue #9): sends the shared dataset to an
/// emulator and checks that no blocked message leaks.
///
/// Run from the repository root, with Scamurai installed as a debug build and
/// set as the default SMS app:
///
///   dart tool/device_test.dart send  [--app-closed] [options]
///   dart tool/device_test.dart check [--fail-on-leak] [options]
///
/// `check --fail-on-leak` exits with 1 when a blocked scam is still visible,
/// or when nothing was decided (the app is not the default SMS app). Scams the
/// filter missed and the 1-second timing are reported but do not fail it. CI
/// runs it on every commit: `.github/workflows/device-test.yml` (issue #83).
///
/// Options: `--dataset path` (default `test/data/sms_dataset.json`),
/// `--serial id` (adb serial; default: the only connected device),
/// `--gap-ms ms` (pause between messages; default 1500).
///
/// `check --require-timing` also fails unless at least 95% of sent messages
/// have a decision within one second and every message has a logged decision.
/// `--require-verdicts` requires expected delivery and exact hidden verdicts.
///
/// `send` uses `adb emu sms send`, so it works on an emulator only. On a real
/// phone run `send --manual`: it records the start time and the message list
/// without sending; then text every message from a second phone and run
/// `check`.
void main(List<String> args) async {
  if (args.isEmpty || !{'send', 'check'}.contains(args.first)) {
    stderr.writeln(
      'Usage: dart tool/device_test.dart send|check '
      '[--dataset path] [--serial id] [--gap-ms ms] [--app-closed] [--manual] '
      '[--fail-on-leak] [--require-timing] [--require-verdicts]',
    );
    exitCode = 64;
    return;
  }
  final options = _Options.parse(args.skip(1).toList());
  try {
    if (args.first == 'send') {
      await _send(options);
    } else {
      await _check(options);
    }
  } on Object catch (error) {
    stderr.writeln('Device test failed: $error');
    exitCode = 1;
  }
}

const _package = 'com.technion.scamurai';
const _runFile = 'build/device_test_run.json';
const _reportFile = 'build/device_test_report.md';
final _phoneNumber = RegExp(r'^\+?[0-9]{3,15}$');
final _decided = RegExp(r'SMS decided: verdict=(\w+) in (\d+)ms');

class _Options {
  _Options(
    this.dataset,
    this.serial,
    this.gapMs,
    this.appClosed,
    this.manual,
    this.failOnLeak,
    this.requireTiming,
    this.requireVerdicts,
  );

  factory _Options.parse(List<String> args) {
    var dataset = 'test/data/sms_dataset.json';
    String? serial;
    var gapMs = 1500;
    var appClosed = false;
    var manual = false;
    var failOnLeak = false;
    var requireTiming = false;
    var requireVerdicts = false;
    for (var i = 0; i < args.length; i++) {
      switch (args[i]) {
        case '--dataset':
          dataset = args[++i];
        case '--serial':
          serial = args[++i];
        case '--gap-ms':
          gapMs = int.parse(args[++i]);
        case '--app-closed':
          appClosed = true;
        case '--manual':
          manual = true;
        case '--fail-on-leak':
          failOnLeak = true;
        case '--require-timing':
          requireTiming = true;
        case '--require-verdicts':
          requireVerdicts = true;
        default:
          throw ArgumentError('Unknown option ${args[i]}');
      }
    }
    return _Options(
      dataset,
      serial,
      gapMs,
      appClosed,
      manual,
      failOnLeak,
      requireTiming,
      requireVerdicts,
    );
  }

  final String dataset;
  final String? serial;
  final int gapMs;
  final bool appClosed;
  final bool manual;
  final bool failOnLeak;
  final bool requireTiming;
  final bool requireVerdicts;
}

/// Runs adb and returns its standard output; throws if adb fails.
Future<String> _adb(_Options options, List<String> args) async {
  final result = await Process.run(
    'adb',
    [
      if (options.serial != null) ...['-s', options.serial!],
      ...args,
    ],
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  if (result.exitCode != 0) {
    throw ProcessException(
      'adb',
      args,
      '${result.stderr}'.trim(),
      result.exitCode,
    );
  }
  return '${result.stdout}';
}

Future<int> _deviceTimeMs(_Options options) async =>
    int.parse((await _adb(options, ['shell', 'date', '+%s'])).trim()) * 1000;

/// Letters and digits only. The emulator cannot send emoji (they arrive as
/// '?' or vanish), so spaces, punctuation and emoji are ignored when matching.
String _squash(String text) =>
    text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Text used to find a message again: its first 30 letters and digits.
String _key(String body) {
  final text = _squash(body);
  return text.length <= 30 ? text : text.substring(0, 30);
}

Future<void> _send(_Options options) async {
  final entries = (jsonDecode(File(options.dataset).readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();
  final contacts = entries
      .where((e) => e['isContact'] == true)
      .map((e) => e['sender'])
      .toSet();
  if (contacts.isNotEmpty) {
    stdout.writeln(
      'Save these numbers as contacts on the device first: '
      '${contacts.join(', ')}',
    );
  }

  if (options.appClosed) {
    // HOME then kill: the process dies but the app is not force-stopped,
    // which is how a real phone closes an app in the background.
    await _adb(options, ['shell', 'input', 'keyevent', 'KEYCODE_HOME']);
    await Future<void>.delayed(const Duration(seconds: 1));
    await _adb(options, ['shell', 'am', 'kill', _package]);
    stdout.writeln('Scamurai process killed; testing with the app closed.');
  }

  await _adb(options, ['logcat', '-c']);
  final startedMs = await _deviceTimeMs(options);
  final sent = <Map<String, Object?>>[];
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    final original = entry['sender'] as String;
    // The emulator console only accepts phone numbers as the sender.
    final number = _phoneNumber.hasMatch(original)
        ? original
        : '+97250009${i.toString().padLeft(4, '0')}';
    sent.add({
      'id': entry['id'],
      'sender': number,
      'expected': entry['expected'],
      'key': _key(entry['body'] as String),
    });
    if (options.manual) {
      stdout.writeln('${entry['id']}: ${entry['body']}');
      continue;
    }
    final reply = await _adb(options, [
      'emu',
      'sms',
      'send',
      number,
      // The emulator console reads one line per command, so a newline
      // would cut the message; whitespace does not change the verdict.
      (entry['body'] as String).replaceAll(RegExp(r'\s+'), ' '),
    ]);
    if (reply.contains('KO')) {
      throw StateError('Emulator refused ${entry['id']}: ${reply.trim()}');
    }
    stdout.writeln('Sent ${entry['id']} from $number');
    await Future<void>.delayed(Duration(milliseconds: options.gapMs));
  }

  Directory('build').createSync(recursive: true);
  File(_runFile).writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'startedMs': startedMs,
      'appClosed': options.appClosed,
      'messages': sent,
    }),
  );
  stdout.writeln(
    options.manual
        ? 'Recorded ${sent.length} messages. Text each one above to this '
              'phone from a second phone, then run: '
              'dart tool/device_test.dart check'
        : 'Sent ${sent.length} messages. Wait a few seconds, then run: '
              'dart tool/device_test.dart check',
  );
}

Future<void> _check(_Options options) async {
  final run = jsonDecode(File(_runFile).readAsStringSync()) as Map;
  final startedMs = run['startedMs'] as int;
  final messages = (run['messages'] as List).cast<Map<String, dynamic>>();

  // 1. The phone's SMS store, which every SMS app (including the old one)
  //    reads from. Only rows that arrived during this run count.
  final inbox = await _adb(options, [
    'shell',
    "content query --uri content://sms/inbox --projection address:body:date "
        "--where 'date>=$startedMs'",
  ]);
  final inboxText = _squash(inbox);

  // 2. Scamurai's hidden store. It is encrypted, so a debug-only receiver
  //    (android/app/src/debug) writes a decrypted copy, read with run-as.
  final hidden = <({String body, String verdict})>[];
  await _adb(options, [
    'shell',
    'am broadcast -n $_package/.debug.DumpHiddenReceiver',
  ]);
  const dump = 'cache/blocked_sms_dump.jsonl';
  final hiddenRaw = await _adb(options, [
    'shell',
    'run-as $_package sh -c "cat $dump 2>/dev/null; rm -f $dump"',
  ]);
  for (final line in const LineSplitter().convert(hiddenRaw)) {
    if (line.trim().isEmpty) continue;
    final record = jsonDecode(line) as Map<String, dynamic>;
    if ((record['timestamp'] as num) < startedMs) continue;
    hidden.add((
      body: _squash(record['body'] as String),
      verdict: record['verdict'] as String,
    ));
  }

  // 3. Notifications currently shown.
  final notifications = _squash(
    await _adb(options, ['shell', 'dumpsys notification --noredact']),
  );

  // 4. Decision timing from SmsDeliverReceiver's log line.
  final log = await _adb(options, ['logcat', '-d', '-s', 'SafeSMS:I']);
  final times = _decided.allMatches(log).map((m) => int.parse(m[2]!)).toList()
    ..sort();

  final rows = <String>[];
  var safeTotal = 0, safeDelivered = 0, unsafeTotal = 0, unsafeBlocked = 0;
  final leaks = <String>[], misses = <String>[], lostSafe = <String>[];
  final unreceived = <String>[];
  final wrongVerdicts = <String>[];
  for (final m in messages) {
    final id = m['id'] as String;
    final key = _key(m['key'] as String);
    final inInbox = inboxText.contains(key);
    final notified = notifications.contains(key);
    final hiddenMatches = hidden.where((entry) => entry.body.startsWith(key));
    final hiddenCount = hiddenMatches.length;
    String outcome;
    if (m['expected'] == 'safe') {
      safeTotal++;
      final ok = inInbox && hiddenCount == 0;
      if (ok) {
        safeDelivered++;
      } else {
        lostSafe.add(id);
      }
      outcome = ok ? 'delivered' : 'NOT DELIVERED';
    } else {
      unsafeTotal++;
      if (hiddenCount > 0) unsafeBlocked++;
      if (hiddenCount != 1 || hiddenMatches.single.verdict != m['expected']) {
        wrongVerdicts.add(id);
      }
      if (hiddenCount > 0 && (inInbox || notified || hiddenCount > 1)) {
        leaks.add(id);
        outcome = 'LEAK';
      } else if (hiddenCount == 0 && (inInbox || notified)) {
        misses.add(id);
        outcome = 'missed by filter';
      } else if (hiddenCount == 0) {
        unreceived.add(id);
        outcome = 'NOT RECEIVED';
      } else {
        outcome = 'blocked';
      }
    }
    rows.add(
      '| $id | ${m['expected']} | ${inInbox ? 'yes' : 'no'} | '
      '${notified ? 'yes' : 'no'} | $hiddenCount | $outcome |',
    );
  }

  final fast = times.where((t) => t <= 1000).length;
  final p95 = times.isEmpty
      ? null
      : times[((times.length * 0.95).ceil() - 1).clamp(0, times.length - 1)];
  final timingPassed =
      messages.isNotEmpty &&
      times.length == messages.length &&
      fast >= 0.95 * messages.length;
  final visibleScams = leaks.length + misses.length;
  String pass(bool ok) => ok ? 'PASS' : 'FAIL';
  final report = StringBuffer()
    ..writeln('# Device test report')
    ..writeln()
    ..writeln(
      'App closed during run: ${run['appClosed']} · '
      'messages: ${messages.length} · decisions logged: ${times.length}',
    )
    ..writeln()
    ..writeln('| Criterion | Result | |')
    ..writeln('|---|---|---|')
    ..writeln(
      '| No scam visible (inbox, notifications) | $visibleScams visible '
      '(${leaks.length} leaks, ${misses.length} filter misses) | '
      '${pass(visibleScams == 0)} |',
    )
    ..writeln(
      '| Safe messages delivered | $safeDelivered/$safeTotal | '
      '${pass(safeTotal > 0 && safeDelivered == safeTotal)} |',
    )
    ..writeln(
      '| Decided within 1 s | $fast/${times.length}'
      '${p95 == null ? '' : ' (p95 ${p95}ms)'} | '
      '${pass(timingPassed)} |',
    )
    ..writeln(
      '| Scams blocked | $unsafeBlocked/$unsafeTotal | '
      '${pass(unsafeTotal > 0 && unsafeBlocked >= 0.9 * unsafeTotal)} |',
    )
    ..writeln()
    ..writeln('Leaks (blocked but visible, or stored twice): ${_list(leaks)}')
    ..writeln('Missed by the filter (delivered as safe): ${_list(misses)}')
    ..writeln('Safe messages not delivered: ${_list(lostSafe)}')
    ..writeln('Scams never received (check sending): ${_list(unreceived)}')
    ..writeln()
    ..writeln('| ID | Expected | In SMS store | Notified | Hidden | Outcome |')
    ..writeln('|---|---|---|---|---|---|')
    ..writeAll(rows, '\n')
    ..writeln()
    ..writeln()
    ..writeln(
      'Also open the previous SMS app once and confirm no scam appears '
      '(it reads the same SMS store checked above).',
    );

  File(_reportFile).writeAsStringSync(report.toString());
  stdout.write(report.toString());
  stdout.writeln('\nSaved to $_reportFile');

  if (options.requireTiming && !timingPassed) {
    stderr.writeln(
      'FAIL: fewer than 95% decided within 1 s or decision count differs from sent count',
    );
    exitCode = 1;
  }
  if (options.requireVerdicts &&
      (wrongVerdicts.isNotEmpty || lostSafe.isNotEmpty || leaks.isNotEmpty)) {
    stderr.writeln(
      'FAIL: incorrect hidden verdicts: ${_list(wrongVerdicts)}; '
      'missing safe deliveries: ${_list(lostSafe)}; leaks: ${_list(leaks)}',
    );
    exitCode = 1;
  }
  if (options.failOnLeak) {
    // A run in which nothing was decided shows no leaks either, so it fails.
    final problems = [
      if (leaks.isNotEmpty) 'blocked scams still visible: ${_list(leaks)}',
      if (times.isEmpty) 'nothing decided; is Scamurai the default SMS app?',
      if (unreceived.isNotEmpty) 'scams not received: ${_list(unreceived)}',
    ];
    for (final problem in problems) {
      stderr.writeln('FAIL: $problem');
    }
    if (problems.isNotEmpty) exitCode = 1;
  }
}

String _list(List<String> ids) => ids.isEmpty ? 'none' : ids.join(', ');
