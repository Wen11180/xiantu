// Offline only. Synthetic values throughout. Never launches adb.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'collect_memory.dart' as collector;

const package = 'com.xiantu.xiantu';
const device = 'synthetic-private device model:private transport_id:87';
const list = 'List of devices attached\n';
const starting = '* daemon not running; starting now at tcp:5037';
const started = '* daemon started successfully';
const startup = '$starting\n$started\n';
const header = '** MEMINFO in pid 73645 [$package] **';
const totals = 'TOTAL PSS: 12340    TOTAL RSS: 56000   TOTAL SWAP PSS: 321';
const dump =
    '''Applications Memory Usage (in Kilobytes):
Uptime: 555 Realtime: 555
$header
 App Summary
                    Pss(KB)                 Rss(KB)
                     ------                  ------
            Java Heap: 3000                    5200
           Graphics:   1999                    4000
       $totals
''';

void check(bool condition, String label) {
  if (!condition) throw StateError('Offline check failed: $label');
}

ProcessResult reply(String output, {int code = 0, String error = ''}) =>
    ProcessResult(0, code, output, error);

Future<void> main(List<String> args) async {
  // Exercise real pipe reads and timeout using only a local Dart child.
  if (args.contains('--sleep')) {
    await Future<void>.delayed(const Duration(seconds: 15));
    return;
  }
  if (args.contains('--pipes')) {
    stdout.write('synthetic');
    stderr.write('private');
    exitCode = 7;
    return;
  }
  final dir = Directory.current.createTempSync('offline-memory-');
  final file = File('${dir.path}/synthetic-private.jsonl');
  final options = [
    '--authorized',
    '--scene',
    'gender',
    '--out',
    file.path,
    '--interval-ms',
    '250',
    '--timeout-ms',
    '3456',
  ];
  final listing = reply('$list$device\n');
  final pid = reply('73645\n');
  final memory = reply(dump);
  var cases = 0;

  Future<void> test(
    String expected,
    List<Object> responses, {
    List<String> extra = const [],
    int samples = 1,
    int valid = 0,
  }) async {
    final calls = <String>[];
    final messages = <String>[];
    final result = await collector.runCollector(
      [...options, '--samples', '$samples', ...extra],
      log: messages.add,
      simulatedAdb: (command, timeout) async {
        check(timeout.inMilliseconds == 3456, 'timeout propagated');
        calls.add(command.join(' '));
        final value = responses[calls.length - 1];
        if (value is ProcessResult) return value;
        throw value;
      },
    );
    final raw = file.readAsStringSync();
    file.deleteSync();
    final rows = const LineSplitter()
        .convert(raw)
        .map(jsonDecode)
        .cast<Map<String, dynamic>>()
        .toList();
    final label = '$expected case ${cases + 1}';
    check(
      !RegExp(
        r'private|73645|transport_id|MEMINFO|xiantu|daemon|tcp:5037',
      ).hasMatch('$raw$messages'),
      '$label privacy',
    );
    for (final row in rows) {
      final allowed = switch (row['type']) {
        'start' => {
          'type',
          'schema',
          'source',
          'scene',
          'mode',
          'planned_samples',
          'interval_ms',
          'timeout_ms',
        },
        'sample' => {
          'type',
          'index',
          'elapsed_ms',
          'duration_ms',
          'pss_kb',
          'rss_kb',
        },
        'end' when expected == 'complete' => {
          'type',
          'status',
          'valid_samples',
          'observed_max_pss_kb',
          'observed_max_rss_kb',
        },
        'end' => {'type', 'status', 'valid_samples', 'reason'},
        _ => throw StateError('Unexpected row type'),
      };
      check(
        allowed.length == row.length && row.keys.every(allowed.contains),
        '$label fields',
      );
    }
    check(
      calls.length == responses.length && calls.first == 'devices -l',
      '$label command count',
    );
    for (var i = 1; i < calls.length; i++) {
      final action = i % 3 == 2 ? 'dumpsys meminfo --local -s' : 'pidof';
      check(calls[i] == '-t 87 shell $action $package', '$label target');
    }
    check(
      rows.length == valid + 2 &&
          rows.first['type'] == 'start' &&
          rows.first['source'] == 'synthetic' &&
          rows.first['schema'] == 'device-001-process-memory-v1' &&
          rows.first['mode'] ==
              (extra.contains('--mode') ? extra.last : 'unspecified') &&
          rows.first['timeout_ms'] == 3456 &&
          rows.first['scene'] == 'gender' &&
          rows.first['interval_ms'] == 250 &&
          rows.first['planned_samples'] == samples,
      '$label metadata',
    );
    final end = rows.last;
    check(end['type'] == 'end' && end['valid_samples'] == valid, '$label end');
    if (expected == 'complete') {
      check(
        result == 0 &&
            end['status'] == expected &&
            end['observed_max_pss_kb'] == 12340 &&
            end['observed_max_rss_kb'] == (valid == 1 ? 56000 : 57000),
        '$label success',
      );
    } else {
      check(
        result == 1 &&
            end['status'] == 'failed' &&
            end['reason'] == expected &&
            messages.single == expected,
        '$label failure',
      );
    }
    for (var i = 1; i <= valid; i++) {
      final row = rows[i];
      check(
        row['type'] == 'sample' &&
            row['index'] == i &&
            row['elapsed_ms'] >= 250 * (i - 1) &&
            row['duration_ms'] >= 0 &&
            row['pss_kb'] == (i == 1 ? 12340 : 12000) &&
            row['rss_kb'] == (i == 1 ? 56000 : 57000),
        '$label sample',
      );
    }
    cases++;
  }

  try {
    final many = reply('${list}other device transport_id:99\n$device\n');
    final second = dump
        .replaceAll('\n', '\r\n')
        .replaceFirst('12340', '12000')
        .replaceFirst('56000', '57000')
        .replaceFirst('SWAP PSS', 'SWAP (KB)');
    await test('complete', [listing, pid, memory, pid], valid: 1);
    // Only a successful enumeration may emit this exact two-line notice.
    for (final notice in [
      startup,
      startup.replaceAll('\n', '\r\n'),
      startup.trimRight(),
    ]) {
      await test('complete', [
        reply('$list$device', error: notice),
        pid,
        memory,
        pid,
      ], valid: 1);
    }
    await test('no_device', [reply(list, error: startup)]);
    await test('adb_failed', [reply('$list$device', code: 1, error: startup)]);
    for (final unexpected in [
      starting,
      started,
      '$started\n$starting',
      startup.replaceFirst('5037', '5038'),
      'private\n$startup',
      '${startup}private',
      '$startup\n',
      '$starting\nprivate\n$started',
      '$startup$startup',
      ' ',
    ]) {
      await test('adb_failed', [reply('$list$device', error: unexpected)]);
    }
    final noisyPid = reply('73645', error: startup);
    await test('adb_failed', [listing, noisyPid]);
    await test('adb_failed', [listing, pid, reply(dump, error: startup)]);
    await test('adb_failed', [listing, pid, memory, noisyPid]);
    await test(
      'complete',
      [listing, pid, reply('private\n$dump'), pid],
      valid: 1,
      extra: ['--mode', 'low_power'],
    );
    await test(
      'complete',
      [many, pid, memory, pid, pid, reply(second), pid],
      samples: 2,
      valid: 2,
      extra: ['--transport', '87', '--mode', 'normal'],
    );
    await test('no_device', [reply('$list\n')]);
    await test('multiple_devices', [many]);
    final mixed = reply('${list}private unauthorized transport_id:99\n$device');
    await test('multiple_devices', [mixed]);
    await test('device_unavailable', [mixed], extra: ['--transport', '99']);
    await test(
      'complete',
      [mixed, pid, memory, pid],
      valid: 1,
      extra: ['--transport', '87', '--mode', 'reduced_motion'],
    );
    await test('transport_not_found', [many], extra: ['--transport', '11']);
    for (final state in ['offline', 'unauthorized', 'no permissions']) {
      await test('device_unavailable', [
        reply('${list}private $state transport_id:87'),
      ]);
    }
    await test('invalid_devices', [reply('${list}private device')]);
    await test('invalid_devices', [reply('$list$device transport_id:97')]);
    await test(
      'invalid_devices',
      [reply('$list$device\n$device')],
      extra: ['--transport', '87'],
    );
    await test('process_missing', [listing, reply('', code: 1)]);
    await test('process_missing', [
      listing,
      pid,
      reply('No process found for: $package'),
    ]);
    await test('process_missing', [listing, pid, memory, reply('')]);
    await test('invalid_pid', [listing, reply('73645 12345')]);
    await test('invalid_pid', [listing, reply('73645; private')]);
    await test('process_changed', [listing, pid, memory, reply('12345')]);
    await test(
      'process_changed',
      [listing, pid, memory, pid, reply('12345')],
      samples: 2,
      valid: 1,
    );
    await test('process_changed', [
      listing,
      pid,
      reply(dump.replaceFirst('73645', '12345')),
    ]);
    await test('invalid_process', [
      listing,
      pid,
      reply(dump.replaceFirst(package, '$package:private')),
    ]);
    await test('invalid_process', [listing, pid, reply('$dump$dump')]);
    await test('invalid_process', [listing, pid, reply(totals)]);
    for (final altered in [
      dump.replaceFirst('App Summary', 'Objects'),
      dump.replaceAll('(KB)', '(MB)'),
      dump.replaceFirst('Rss(KB)', ''),
    ]) {
      await test('invalid_totals', [listing, pid, reply(altered)]);
    }
    for (final replacement in [
      'TOTAL PSS: 12340   TOTAL SWAP PSS: 56000',
      'TOTAL RSS: 56000',
      'TOTAL 12340 0 0 321 56000',
      '$totals\n$totals',
      'TOTAL PSS: 0 TOTAL RSS: 56000',
      'TOTAL PSS: -1 TOTAL RSS: 56000',
      'TOTAL PSS: 12340 TOTAL RSS: 42.5',
      'TOTAL PSS: 12340 TOTAL RSS: 56MB',
      'TOTAL PSS: 12340 TOTAL RSS: 56000 TOTAL SWAP PSS:',
    ]) {
      await test('invalid_totals', [
        listing,
        pid,
        reply(dump.replaceFirst(totals, replacement)),
      ]);
    }
    await test('adb_failed', [reply('$list$device', code: 1)]);
    await test('adb_failed', [listing, pid, memory, reply('73645', code: 1)]);
    await test('adb_failed', [
      listing,
      pid,
      reply(dump, code: 1, error: 'private'),
    ]);
    await test('adb_failed', [listing, pid, reply(dump, error: 'private')]);
    await test('adb_failed', [
      listing,
      pid,
      reply('Permission Denial: private\n$dump'),
    ]);
    await test('adb_failed', [listing, pid, reply('${dump}DUMP TIMEOUT')]);
    await test('adb_unavailable', [
      const ProcessException('private', ['private']),
    ]);
    await test('timeout', [listing, pid, TimeoutException('private')]);
    await test(
      'timeout',
      [listing, pid, memory, pid, pid, memory, TimeoutException('private')],
      samples: 2,
      valid: 1,
    );
    await test('collection_failed', [listing, StateError('private')]);

    file.writeAsStringSync('keep');
    for (final (bad, expected) in [
      (<String>[], 64),
      (options.skip(1).toList(), 64),
      ([...options, '--scene', 'gender'], 64),
      ([...options, '--samples', '0'], 64),
      ([...options, '--transport', '-1'], 64),
      ([...options, '--mode', 'private'], 64),
      ([...options, '--private'], 64),
      (['--authorized', '--scene', 'private', '--out', file.path], 64),
      (['--authorized', '--scene', 'gender', '--out', 'private.txt'], 64),
      (
        [
          '--authorized',
          '--scene',
          'gender',
          '--out',
          file.path,
          '--interval-ms',
          '249',
        ],
        64,
      ),
      (
        [
          '--authorized',
          '--scene',
          'gender',
          '--out',
          file.path,
          '--timeout-ms',
          '99999',
        ],
        64,
      ),
      (options, 74),
      (['--help'], 0),
    ]) {
      final log = <String>[];
      var invoked = false;
      final result = await collector.runCollector(
        bad,
        log: log.add,
        simulatedAdb: (_, _) async {
          invoked = true;
          return listing;
        },
      );
      check(
        result == expected &&
            !invoked &&
            !log.join().contains('private') &&
            file.readAsStringSync() == 'keep',
        'CLI guard $cases',
      );
      cases++;
    }
  } finally {
    if (file.existsSync()) file.deleteSync();
    dir.deleteSync();
  }

  Future<ProcessResult> child(String option, int ms) => collector.runCommand(
    Platform.resolvedExecutable,
    [Platform.script.toFilePath(), option],
    Duration(milliseconds: ms),
  );
  final pipes = await child('--pipes', 10000);
  check(
    pipes.exitCode == 7 &&
        pipes.stdout == 'synthetic' &&
        pipes.stderr == 'private',
    'child pipes',
  );
  final timer = Stopwatch()..start();
  try {
    await child('--sleep', 300);
    throw StateError('Timeout not enforced');
  } on TimeoutException {
    check(timer.elapsedMilliseconds < 5000, 'child timeout');
  }
  stdout.writeln('PASS: ${cases + 2} offline checks (synthetic only, no adb).');
}
