import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Real Ticker-driven animation time & phase driver with genuine frame-rate
/// throttling for low-power mode (~30fps / 33.3ms interval) and instant freeze
/// on reduced motion, hidden page visibility, or background app lifecycle.
///
/// Accumulates continuous active time ([activeSeconds]) without accumulating
/// background or hidden time, enabling incommensurate multi-period layers
/// (mist 42/54s, water 7.3/8.9s, foliage 11.7/14.3s, breath 5.6/5.2s, qi 9-15s)
/// to run from a single Ticker without phase jumps on resume.
class ThrottledFrameDriver extends ChangeNotifier {
  ThrottledFrameDriver({
    required TickerProvider vsync,
    this.cycleDuration = const Duration(seconds: 18),
    Duration lowPowerFrameInterval = const Duration(microseconds: 33333),
    Duration initialActiveTime = Duration.zero,
  })  : _lowPowerFrameInterval = lowPowerFrameInterval,
        _accumulatedActive = initialActiveTime {
    _recomputePhase();
    _ticker = vsync.createTicker(_onTick);
  }

  final Duration cycleDuration;
  final Duration _lowPowerFrameInterval;
  late final Ticker _ticker;

  double _phase = 0.0;
  Duration _accumulatedActive;
  Duration? _lastTickElapsed;
  bool _lowPowerMode = false;
  bool _shouldRun = false;
  int _emittedFrames = 0;

  /// Low-power cadence accumulator.
  ///
  /// The previous gate rejected any tick whose delta from the last *accepted*
  /// tick was below [_lowPowerFrameInterval]. That quantises the cadence to a
  /// whole number of vsync ticks, so the achieved rate depends on the display
  /// refresh rate instead of the documented 30fps target. Measured in the
  /// DEVICE-001 host probe with a 60Hz (16ms) tick stream, the old gate emitted
  /// 40 frames in 1.92s = **20.83fps** — a 31% shortfall that reads as stutter,
  /// because accepting needed 3 ticks (48ms) per frame.
  ///
  /// The accumulator keeps the remainder instead: after every emission exactly
  /// one [_lowPowerFrameInterval] is consumed from the carried time, so the
  /// long-run average cadence equals the target regardless of tick rate
  /// (30.0fps at 33.333ms), while still emitting at most one frame per tick.
  Duration _lowPowerCarry = Duration.zero;

  double get phase => _phase;
  Duration get accumulatedActive => _accumulatedActive;
  double get activeSeconds => _accumulatedActive.inMicroseconds / 1000000.0;
  bool get isRunning => _ticker.isActive;
  int get emittedFrames => _emittedFrames;

  void _recomputePhase() {
    final int cycleMicros = cycleDuration.inMicroseconds;
    if (cycleMicros > 0) {
      _phase = (_accumulatedActive.inMicroseconds % cycleMicros) / cycleMicros;
    }
  }

  void updateConfig({
    required bool shouldRun,
    required bool lowPowerMode,
  }) {
    _lowPowerMode = lowPowerMode;
    if (_shouldRun == shouldRun) {
      return;
    }
    _shouldRun = shouldRun;
    if (_shouldRun) {
      _lastTickElapsed = null;
      // Start the low-power cadence from a clean slate so a resume does not
      // immediately burn a carried interval.
      _lowPowerCarry = Duration.zero;
      if (!_ticker.isActive) {
        _ticker.start();
      }
    } else {
      if (_ticker.isActive) {
        _ticker.stop();
      }
    }
  }

  void _onTick(Duration elapsed) {
    if (!_shouldRun) {
      _ticker.stop();
      return;
    }

    final Duration delta = _lastTickElapsed == null
        ? Duration.zero
        : (elapsed - _lastTickElapsed!);
    _lastTickElapsed = elapsed;

    // Genuine ~30fps throttling with remainder carry (see [_lowPowerCarry]).
    // `delta` still accumulates into [activeSeconds] for every vsync tick, so
    // layer phases stay wall-clock accurate; only the repaint notification is
    // rate-limited.
    if (_lowPowerMode) {
      _lowPowerCarry += delta;
      if (_lowPowerCarry + const Duration(microseconds: 500) <
          _lowPowerFrameInterval) {
        _accumulatedActive += delta;
        return;
      }
      // Consume exactly one interval; keep the remainder for the next frame.
      _lowPowerCarry -= _lowPowerFrameInterval;
      if (_lowPowerCarry < Duration.zero) {
        _lowPowerCarry = Duration.zero;
      }
    }

    _accumulatedActive += delta;

    _recomputePhase();
    _emittedFrames += 1;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
