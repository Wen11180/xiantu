// DEVICE-001 / D-06. Android main-process snapshots only.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

const _package = 'com.xiantu.xiantu';
const _scenes = {
  'male_dawn',
  'female_dawn',
  'male_night',
  'female_night',
  'gender',
  'daynight',
  'combined',
  'rapid',
  'soak',
  'pulse',
  'practice',
  'navigation',
  'background',
  'lock',
};
final _usage =
    '''Only with explicit device permission:
dart collect_memory.dart --authorized --scene NAME --out NEW.jsonl
  [--transport ID] [--samples 1..10000] [--interval-ms 250..60000]
  [--timeout-ms 100..60000] [--mode normal|low_power|reduced_motion]
Scenes: ${_scenes.join(', ')}
Defaults: one sample, 1000 ms interval, 5000 ms per adb call, unspecified mode.
Use --transport with the current transport_id when multiple devices are listed.''';

typedef Adb = Future<ProcessResult> Function(List<String>, Duration);

Future<ProcessResult> _runAdb(List<String> command, Duration timeout) =>
    runCommand(Platform.isWindows ? 'adb.exe' : 'adb', command, timeout);

// Drain both pipes concurrently. A timeout must also kill the local client,
// including one that finishes starting after the deadline.
Future<ProcessResult> runCommand(
  String executable,
  List<String> args,
  Duration timeout,
) {
  Process? child;
  var expired = false;
  Future<ProcessResult> capture() async {
    final process = await Process.start(executable, args);
    child = process;
    if (expired) process.kill(ProcessSignal.sigkill);
    final (code, output, error, _) = await (
      process.exitCode,
      process.stdout.transform(utf8.decoder).join(),
      process.stderr.transform(utf8.decoder).join(),
      process.stdin.close(),
    ).wait;
    return ProcessResult(process.pid, code, output, error);
  }

  return capture().timeout(
    timeout,
    onTimeout: () {
      expired = true;
      child?.kill(ProcessSignal.sigkill);
      throw TimeoutException('timeout');
    },
  );
}

class _Failure implements Exception {
  const _Failure(this.reason);
  final String reason;
}

// A cold adb server can report startup on stderr during the first listing.
// Preserve every character except CRLF and the optional final line ending.
bool _isStartupNotice(List<String> args, String error) {
  if (args case ['devices', '-l']) {
    const notice =
        '* daemon not running; starting now at tcp:5037\n'
        '* daemon started successfully';
    final normalized = error.replaceAll('\r\n', '\n');
    return normalized == notice || normalized == '$notice\n';
  }
  return false;
}

String _selectTransport(String output, String? requested) {
  final lines = const LineSplitter()
      .convert(output)
      .where((s) => s.trim().isNotEmpty);
  if (lines.isEmpty || lines.first.trim() != 'List of devices attached') {
    throw const _Failure('invalid_devices');
  }
  final devices = lines.skip(1).toList();
  if (devices.isEmpty) throw const _Failure('no_device');
  if (devices.length > 1 && requested == null) {
    throw const _Failure('multiple_devices');
  }
  final id = RegExp(r'\stransport_id:([1-9]\d{0,9})$');
  final matches = devices.where(
    (s) => requested == null || id.firstMatch(s.trim())?[1] == requested,
  );
  if (matches.isEmpty) throw const _Failure('transport_not_found');
  if (matches.length != 1) throw const _Failure('invalid_devices');
  final selected = matches.single.trim();
  if (!RegExp(r'^\S+\s+device(?:\s|$)').hasMatch(selected)) {
    throw const _Failure('device_unavailable');
  }
  if ('transport_id:'.allMatches(selected).length != 1) {
    throw const _Failure('invalid_devices');
  }
  return id.firstMatch(selected)?[1] ??
      (throw const _Failure('invalid_devices'));
}

// Accept one main-process App Summary. Never guess columns from a TOTAL row,
// combine processes, or mistake TOTAL SWAP PSS for process PSS.
({int pss, int rss}) _memory(String output, String pid) {
  if (output.contains('No process found for:')) {
    throw const _Failure('process_missing');
  }
  if (RegExp(
    r'error|failed|exception|denial|denied|timeout|timed out|unknown argument',
    caseSensitive: false,
  ).hasMatch(output)) {
    throw const _Failure('adb_failed');
  }
  final header = RegExp(
    r'^\*\* MEMINFO in pid (\d+) \[([^\]]+)\] \*\*$',
    multiLine: true,
  ).firstMatch(output);
  if (header == null ||
      header[2] != _package ||
      'MEMINFO in pid'.allMatches(output).length != 1) {
    throw const _Failure('invalid_process');
  }
  if (header[1] != pid) throw const _Failure('process_changed');
  final summary = output
      .substring(header.end)
      .split(RegExp(r'^\s*App Summary\s*$', multiLine: true));
  final units = RegExp(r'^\s*Pss\(KB\)\s+Rss\(KB\)\s*$', multiLine: true);
  final pair = RegExp(
    r'\n[ \t]*TOTAL PSS:\s*([1-9]\d{0,9})\s+TOTAL RSS:\s*([1-9]\d{0,9})'
    r'(?:\s+TOTAL SWAP (?:PSS|\(KB\)):\s*\d+)?\s*$',
  ).firstMatch(summary.last);
  if (summary.length != 2 ||
      !units.hasMatch(summary.last) ||
      pair == null ||
      RegExp(r'TOTAL (PSS|RSS)').allMatches(output).length != 2) {
    throw const _Failure('invalid_totals');
  }
  return (pss: int.parse(pair[1]!), rss: int.parse(pair[2]!));
}

Future<void> _sample(
  Adb adb,
  Duration timeout,
  String? requested,
  int samples,
  int interval,
  void Function(Map<String, Object>) write,
) async {
  Future<String> run(List<String> args, {bool pid = false}) async {
    final result = await adb(args, timeout);
    final output = (result.stdout as String).trim();
    final error = result.stderr as String;
    if (pid &&
        output.isEmpty &&
        error.isEmpty &&
        (result.exitCode == 0 || result.exitCode == 1)) {
      throw const _Failure('process_missing');
    }
    if (result.exitCode != 0 ||
        (error.isNotEmpty && !_isStartupNotice(args, error))) {
      throw const _Failure('adb_failed');
    }
    return output;
  }

  final id = _selectTransport(await run(['devices', '-l']), requested);
  final shell = ['-t', id, 'shell'];
  String? originalPid;
  Future<String> checkProcess() async {
    final value = await run([...shell, 'pidof', _package], pid: true);
    if (!RegExp(r'^[1-9]\d{0,9}$').hasMatch(value)) {
      throw const _Failure('invalid_pid');
    }
    originalPid ??= value;
    if (value != originalPid) throw const _Failure('process_changed');
    return value;
  }

  final clock = Stopwatch()..start();
  var next = 0;
  var maxPss = 0;
  var maxRss = 0;
  for (var i = 1; i <= samples; i++) {
    while (clock.elapsedMilliseconds < next) {
      await Future<void>.delayed(
        Duration(milliseconds: next - clock.elapsedMilliseconds),
      );
    }
    final start = clock.elapsedMilliseconds;
    next = start + interval;
    final pid = await checkProcess();
    final output = await run([
      ...shell,
      'dumpsys',
      'meminfo',
      '--local',
      '-s',
      _package,
    ]);
    final memory = _memory(output, pid);
    await checkProcess();
    write({
      'type': 'sample',
      'index': i,
      'elapsed_ms': start,
      'duration_ms': clock.elapsedMilliseconds - start,
      'pss_kb': memory.pss,
      'rss_kb': memory.rss,
    });
    maxPss = max(maxPss, memory.pss);
    maxRss = max(maxRss, memory.rss);
  }
  write({
    'type': 'end',
    'status': 'complete',
    'valid_samples': samples,
    'observed_max_pss_kb': maxPss,
    'observed_max_rss_kb': maxRss,
  });
}

Future<int> runCollector(
  List<String> args, {
  required Adb? simulatedAdb,
  required void Function(String) log,
}) async {
  if (args.length == 1 && args.single == '--help') {
    log(_usage);
    return 0;
  }
  final options = <String, String>{};
  const keys = {
    '--scene',
    '--mode',
    '--samples',
    '--interval-ms',
    '--timeout-ms',
    '--transport',
    '--out',
  };
  int number(String key, int fallback, int min, int max) {
    if (!options.containsKey(key)) return fallback;
    final raw = options[key]!;
    final n = int.tryParse(raw);
    if (n == null || n < min || n > max || raw != '$n') {
      throw const FormatException();
    }
    return n;
  }

  try {
    for (var i = 0; i < args.length; i++) {
      final key = args[i];
      if (options.containsKey(key)) throw const FormatException();
      if (key == '--authorized') {
        options[key] = 'yes';
      } else if (keys.contains(key) && i + 1 < args.length) {
        options[key] = args[++i];
      } else {
        throw const FormatException();
      }
    }
    final scene = options['--scene'];
    final mode = options['--mode'] ?? 'unspecified';
    final path = options['--out'];
    final transport = options['--transport'];
    if (!options.containsKey('--authorized') ||
        scene == null ||
        !_scenes.contains(scene) ||
        !const {
          'normal',
          'low_power',
          'reduced_motion',
          'unspecified',
        }.contains(mode) ||
        path == null ||
        !path.endsWith('.jsonl') ||
        path.startsWith(RegExp(r'^[\\/]{2}')) ||
        (transport != null && !RegExp(r'^[1-9]\d{0,9}$').hasMatch(transport))) {
      throw const FormatException();
    }
    final samples = number('--samples', 1, 1, 10000);
    final interval = number('--interval-ms', 1000, 250, 60000);
    final timeout = number('--timeout-ms', 5000, 100, 60000);
    final file = File(path)..createSync(exclusive: true);
    final sink = file.openSync(mode: FileMode.writeOnlyAppend);
    var valid = 0;
    void write(Map<String, Object> row) {
      sink.writeStringSync('${jsonEncode(row)}\n');
      sink.flushSync();
      if (row['type'] == 'sample') valid++;
    }

    try {
      write({
        'type': 'start',
        'schema': 'device-001-process-memory-v1',
        'source': simulatedAdb == null ? 'adb_meminfo' : 'synthetic',
        'scene': scene,
        'mode': mode,
        'planned_samples': samples,
        'interval_ms': interval,
        'timeout_ms': timeout,
      });
      await _sample(
        simulatedAdb ?? _runAdb,
        Duration(milliseconds: timeout),
        transport,
        samples,
        interval,
        write,
      );
      return 0;
    } on FileSystemException {
      rethrow;
    } catch (error) {
      // Never echo exception text, paths, device identifiers or child output.
      final reason = switch (error) {
        _Failure() => error.reason,
        TimeoutException() => 'timeout',
        ProcessException() => 'adb_unavailable',
        _ => 'collection_failed',
      };
      write({
        'type': 'end',
        'status': 'failed',
        'valid_samples': valid,
        'reason': reason,
      });
      log(reason);
      return 1;
    } finally {
      sink.closeSync();
    }
  } on FormatException {
    log(_usage);
    return 64;
  } on FileSystemException {
    log('output_error');
    return 74;
  }
}

Future<void> main(List<String> args) async {
  exitCode = await runCollector(args, simulatedAdb: null, log: stderr.writeln);
}
