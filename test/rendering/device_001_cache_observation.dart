import 'package:flutter/painting.dart';

/// Observe public cache operations without resolving providers, registering
/// stream listeners or changing eviction policy. Internal transitions (e.g.
/// asynchronous decode completion) can still occur between observations.
class ObservingImageCache extends ImageCache {
  void Function(String point, Object key)? onSample;

  @override
  ImageStreamCompleter? putIfAbsent(
    Object key,
    ImageStreamCompleter Function() loader, {
    ImageErrorListener? onError,
  }) {
    final result = super.putIfAbsent(key, loader, onError: onError);
    onSample?.call('after_put', key);
    return result;
  }

  @override
  bool evict(Object key, {bool includeLive = true}) {
    onSample?.call('before_evict', key);
    final result = super.evict(key, includeLive: includeLive);
    onSample?.call('after_evict', key);
    return result;
  }
}

/// A synchronous reading. Cache counters are global. Asset lists and RGBA8
/// calculations below cover only the distinct keys supplied by this probe.
class CacheObservation {
  CacheObservation(ImageCache cache, Map<AssetBundleImageKey, int> rgba8ByKey)
    : cacheBytes = cache.currentSizeBytes,
      cacheEntries = cache.currentSize,
      liveImages = cache.liveImageCount,
      pendingImages = cache.pendingImageCount {
    for (final entry in rgba8ByKey.entries) {
      final status = cache.statusForKey(entry.key);
      final path = entry.key.name;
      // tracked = pending || keepAlive || live. Only pending and keepAlive
      // are mutually exclusive. Preserve live as an overlapping flag.
      if (status.live) live.add(path);
      if (status.pending) {
        pending.add(path);
        pendingIfDecoded += entry.value;
      } else if (status.keepAlive) {
        keepAlive.add(path);
        keepAliveBytes += entry.value;
      } else if (status.live) {
        liveOnly.add(path);
        liveOnlyIfDecoded += entry.value;
      } else {
        untracked.add(path);
      }
    }
  }

  final int cacheBytes;
  final int cacheEntries;
  final int liveImages;
  final int pendingImages;
  final keepAlive = <String>[];
  final live = <String>[];
  final liveOnly = <String>[];
  final pending = <String>[];
  final untracked = <String>[];
  int keepAliveBytes = 0;

  // Neither projection establishes that pixels have been decoded. In
  // particular a disabled cache can report live without tracking pending.
  int liveOnlyIfDecoded = 0;
  int pendingIfDecoded = 0;

  Map<String, Object> get columns => {
    'cache_bytes': cacheBytes,
    'cache_entries': cacheEntries,
    'live_images': liveImages,
    'pending_images': pendingImages,
    'keep_alive_rgba8_bytes': keepAliveBytes,
    'live_only_rgba8_if_decoded': liveOnlyIfDecoded,
    'pending_rgba8_if_decoded': pendingIfDecoded,
    'keep_alive_assets': keepAlive.join('|'),
    'live_assets': live.join('|'),
    'live_only_assets': liveOnly.join('|'),
    'pending_assets': pending.join('|'),
    'untracked_assets': untracked.join('|'),
  };
}
