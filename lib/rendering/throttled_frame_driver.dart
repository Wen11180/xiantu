import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Real Ticker-driven animation phase driver with genuine frame-rate throttling
/// for low-power mode (~30fps / 33.3ms interval) and instant pause on reduced
/// motion, hidden page visibility, or background app lifecycle.
class ThrottledFrameDriver extends ChangeNotifier {
  ThrottledFrameDriver({
    required TickerProvider vsync,
    this.cycleDuration = const Duration(seconds: 18),
    Duration lowPowerFrameInterval = const Duration(microseconds: 33333),
  }) : _lowPowerFrameInterval = lowPowerFrameInterval {
    _ticker = vsync.createTicker(_onTick);
  }

  final Duration cycleDuration;
  final Duration _lowPowerFrameInterval;
  late final Ticker _ticker;

  double _phase = 0.0;
  Duration _lastAcceptedElapsed = Duration.zero;
  Duration _accumulatedActive = Duration.zero;
  Duration _lastTickElapsed = Duration.zero;
  bool _lowPowerMode = false;
  bool _shouldRun = false;
  int _emittedFrames = 0;

  double get phase => _phase;
  bool get isRunning => _ticker.isActive;
  int get emittedFrames => _emittedFrames;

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
      _lastTickElapsed = Duration.zero;
      _lastAcceptedElapsed = Duration.zero;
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

    // Genuine 30fps throttling: skip notifying listeners / repainting when
    // elapsed delta is below 33.33ms in low-power mode.
    if (_lowPowerMode &&
        _lastAcceptedElapsed != Duration.zero &&
        (elapsed - _lastAcceptedElapsed) < _lowPowerFrameInterval) {
      return;
    }

    final Duration delta =
        _lastTickElapsed == Duration.zero ? Duration.zero : (elapsed - _lastTickElapsed);
    _lastTickElapsed = elapsed;
    _lastAcceptedElapsed = elapsed;
    _accumulatedActive += delta;

    final int cycleMicros = cycleDuration.inMicroseconds;
    if (cycleMicros > 0) {
      _phase = (_accumulatedActive.inMicroseconds % cycleMicros) / cycleMicros;
    }
    _emittedFrames += 1;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
