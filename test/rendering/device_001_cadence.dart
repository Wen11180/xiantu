import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/rendering/throttled_frame_driver.dart';

/// Counts driver notifications over a synthetic window, independent of the
/// display refresh rate and the wall time used by the test runner.
Future<int> countCadenceFrames(
  WidgetTester tester, {
  required int ticks,
  required Duration window,
  required bool lowPower,
}) async {
  final driver = ThrottledFrameDriver(vsync: tester);
  var notifications = 0;
  driver.addListener(() => notifications++);
  try {
    driver.updateConfig(shouldRun: true, lowPowerMode: lowPower);
    await tester.pump(); // Establish time zero before counting notifications.
    final start = notifications;
    var elapsed = Duration.zero;
    for (var i = 1; i <= ticks; i++) {
      // Use absolute timestamps so 60, 90 and 120 Hz span the exact window.
      final target = Duration(
        microseconds: (i * window.inMicroseconds) ~/ ticks,
      );
      final before = notifications;
      await tester.pump(target - elapsed);
      expect(notifications - before, inInclusiveRange(0, 1));
      expect(notifications, driver.emittedFrames);
      elapsed = target;
    }
    expect(driver.accumulatedActive, window);
    return notifications - start;
  } finally {
    driver.dispose();
  }
}
