import 'package:matrix/matrix.dart';

class TimelineCache {
  // Map of roomId to its last known timeline
  static final Map<String, Timeline> _cache = {};

  // FIX #8: Max cache size to prevent memory leaks. LRU eviction.
  static const int _maxCacheSize = 20;

  static Timeline? getTimeline(String roomId) {
    final timeline = _cache.remove(roomId);
    if (timeline != null) {
      _cache[roomId] = timeline;
    }
    return timeline;
  }

  static void setTimeline(String roomId, Timeline timeline) {
    // Cancel subscriptions on the old timeline before replacing it
    final old = _cache.remove(roomId);
    if (old != null && !identical(old, timeline)) {
      old.cancelSubscriptions();
    }
    _cache[roomId] = timeline;

    // Evict least-recently-used entries if cache is too large
    while (_cache.length > _maxCacheSize) {
      final oldestKey = _cache.keys.first;
      _cache.remove(oldestKey)?.cancelSubscriptions();
    }
  }

  static void clearTimeline(String roomId) {
    _cache.remove(roomId)?.cancelSubscriptions();
  }

  static void clearAll() {
    for (final timeline in _cache.values) {
      timeline.cancelSubscriptions();
    }
    _cache.clear();
  }

  /// Preload the first N rooms' timelines in the background.
  /// Call this once at app startup (non-blocking).
  /// Clamped to [_maxCacheSize] so most-recent rooms are never evicted by
  /// older rooms loaded later in the same preload pass.
  static Future<void> preloadRooms(
    List<Room> rooms, {
    int limit = _maxCacheSize,
  }) async {
    final effectiveLimit = limit.clamp(0, _maxCacheSize);
    if (effectiveLimit == 0) return;

    final toLoad = rooms
        .where((r) => r.isDirectChat || !r.isSpace)
        .toList()
      ..sort((a, b) {
        final aTs = a.lastEvent?.originServerTs;
        final bTs = b.lastEvent?.originServerTs;
        if (aTs == null || bTs == null) return 0;
        return bTs.compareTo(aTs);
      });

    final limited = toLoad.take(effectiveLimit).toList();

    // Eagerly await the top 5 most recent rooms so chat opens instantly
    final priorityRooms = limited.take(5).toList();
    final priorityResults = await Future.wait(
      priorityRooms.map((room) => room.getTimeline().then<MapEntry<String, Timeline>?>(
            (t) => MapEntry(room.id, t),
            onError: (_) => null,
          )),
      eagerError: false,
    );
    for (final entry in priorityResults) {
      if (entry != null) {
        setTimeline(entry.key, entry.value);
      }
    }

    // Then load the rest in the background
    final remaining = limited.skip(5).toList();
    if (remaining.isEmpty) return;

    const batchSize = 10;
    for (var i = 0; i < remaining.length; i += batchSize) {
      final batch = remaining.skip(i).take(batchSize);
      final results = await Future.wait(
        batch.map((room) => room.getTimeline().then<MapEntry<String, Timeline>?>(
              (t) => MapEntry(room.id, t),
              onError: (_) => null,
            )),
        eagerError: false,
      );
      for (final entry in results) {
        if (entry != null) {
          setTimeline(entry.key, entry.value);
        }
      }
    }
  }
}