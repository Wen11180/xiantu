import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_001_cache_observation.dart';

AssetBundleImageKey _key(String name) =>
    AssetBundleImageKey(bundle: rootBundle, name: name, scale: 1);

void main() {
  // Synthetic pixels, real ImageCache / ImageStreamCompleter transitions.
  testWidgets('pending + live is in flight, keepAlive + live counts once', (
    tester,
  ) async {
    final cache = ObservingImageCache();
    final key = _key('tile');
    final sizes = {key: 24, _key('missing'): 40};
    CacheObservation read() => CacheObservation(cache, sizes);
    final events = <String, CacheObservation>{};
    cache.onSample = (point, _) => events[point] = read();
    final frame = Completer<ImageInfo>();
    final stream = cache.putIfAbsent(
      key,
      () => OneFrameImageStreamCompleter(frame.future),
    )!;
    final listener = ImageStreamListener((info, _) => info.dispose());
    stream.addListener(listener);

    final waiting = events['after_put']!;
    expect(cache.statusForKey(key).tracked, isTrue);
    expect(waiting.pending, ['tile']);
    expect(waiting.live, ['tile']);
    expect(waiting.pendingIfDecoded, 24);
    expect(waiting.keepAliveBytes, 0);
    expect(waiting.liveOnlyIfDecoded, 0);
    expect(waiting.cacheBytes, 0);
    expect(waiting.untracked, ['missing']);

    final image = await tester.runAsync(
      () => createTestImage(width: 3, height: 2, cache: false),
    );
    frame.complete(ImageInfo(image: image!));
    await tester.pump();
    // A second widget with an equal key reuses the same cache entry.
    expect(
      cache.putIfAbsent(_key('tile'), () => throw StateError('reload')),
      same(stream),
    );
    final loaded = read();
    expect(loaded.cacheBytes, 24);
    expect(loaded.keepAliveBytes, 24);
    expect(loaded.keepAlive, ['tile']);
    expect(loaded.live, ['tile']);
    expect(loaded.liveOnlyIfDecoded, 0);
    expect(loaded.pendingIfDecoded, 0);
    expect(loaded.pending, isEmpty);

    stream.removeListener(listener);
    expect(read().live, isEmpty);
    expect(read().keepAliveBytes, 24);
    cache.clear();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('eviction can hide an image still held by a listener', (
    tester,
  ) async {
    final cache = ObservingImageCache();
    final key = _key('sprite');
    CacheObservation read() => CacheObservation(cache, {key: 4});
    final events = <String, CacheObservation>{};
    cache.onSample = (point, _) => events[point] = read();
    final image = await tester.runAsync(() => createTestImage(cache: false));
    final stream = cache.putIfAbsent(
      key,
      () =>
          OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))),
    )!;
    late final ImageInfo held;
    final listener = ImageStreamListener((info, _) => held = info);
    stream.addListener(listener);
    await tester.pump();
    expect(cache.evict(key, includeLive: false), isTrue);
    expect(events['before_evict']!.cacheBytes, 4);
    final liveOnly = events['after_evict']!;
    expect(cache.statusForKey(key).tracked, isTrue);
    expect(liveOnly.liveOnly, ['sprite']);
    expect(liveOnly.liveOnlyIfDecoded, 4);
    expect(liveOnly.keepAliveBytes, 0);
    expect(liveOnly.cacheBytes, 0);
    expect(liveOnly.pendingIfDecoded, 0);

    cache.evict(key); // Default includeLive removes the tracking record.
    expect(cache.statusForKey(key).untracked, isTrue);
    expect(read().untracked, ['sprite']);
    expect(read().liveOnlyIfDecoded, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    final copy = held.clone();
    expect(copy.sizeBytes, 4);
    copy.dispose();
    held.dispose();
    stream.removeListener(listener);
  });

  testWidgets('live alone cannot certify that decoding has finished', (
    tester,
  ) async {
    final cache = ImageCache()..maximumSize = 0;
    final key = _key('uncached');
    final frame = Completer<ImageInfo>();
    cache.putIfAbsent(key, () => OneFrameImageStreamCompleter(frame.future));
    final sample = CacheObservation(cache, {key: 4});
    expect(sample.liveOnly, ['uncached']);
    expect(sample.pending, isEmpty);
    expect(sample.keepAliveBytes, 0);
    expect(sample.cacheBytes, 0);
    expect(frame.isCompleted, isFalse);
    final image = await tester.runAsync(() => createTestImage(cache: false));
    frame.complete(ImageInfo(image: image!));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'pending without live and unrelated cache entries stay separate',
    (tester) async {
      final cache = ImageCache();
      for (final name in ['scene', 'unrelated']) {
        final image = await tester.runAsync(
          () => createTestImage(cache: false),
        );
        cache.putIfAbsent(
          _key(name),
          () => OneFrameImageStreamCompleter(
            Future.value(ImageInfo(image: image!)),
          ),
        );
      }
      await tester.pump();

      final frame = Completer<ImageInfo>();
      final incoming = _key('incoming');
      cache.putIfAbsent(
        incoming,
        () => OneFrameImageStreamCompleter(frame.future),
      );
      cache.clearLiveImages();
      final reading = CacheObservation(cache, {_key('scene'): 4, incoming: 8});
      expect(reading.columns['cache_bytes'], 8);
      expect(reading.columns['keep_alive_rgba8_bytes'], 4);
      expect(reading.columns['pending_rgba8_if_decoded'], 8);
      expect(reading.columns['pending_assets'], 'incoming');
      expect(reading.live, isEmpty);
      expect(reading.liveOnly, isEmpty);
      expect(reading.keepAlive, ['scene']);

      final image = await tester.runAsync(
        () => createTestImage(width: 2, cache: false),
      );
      frame.complete(ImageInfo(image: image!));
      await tester.pump();
      expect(cache.currentSizeBytes, 16);
      cache.clear();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
