import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:Pulsly/services/timeline_cache.dart';

// Fake Timeline die de Timeline interface implementeert
class FakeTimeline implements Timeline {
  final String roomId;
  int cancelCount = 0;
  FakeTimeline(this.roomId);

  @override
  void cancelSubscriptions() {
    cancelCount++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('TimelineCache', () {
    setUp(() {
      TimelineCache.clearAll();
    });

    test('getTimeline retourneert null voor onbekende room', () {
      expect(TimelineCache.getTimeline('!abc:server'), isNull);
    });

    test('setTimeline en getTimeline werken correct', () {
      final timeline = FakeTimeline('!abc:server');
      TimelineCache.setTimeline('!abc:server', timeline);
      expect(TimelineCache.getTimeline('!abc:server'), same(timeline));
    });

    test('clearTimeline verwijdert één room', () {
      TimelineCache.setTimeline('!abc:server', FakeTimeline('!abc:server'));
      TimelineCache.setTimeline('!def:server', FakeTimeline('!def:server'));

      TimelineCache.clearTimeline('!abc:server');
      expect(TimelineCache.getTimeline('!abc:server'), isNull);
      expect(TimelineCache.getTimeline('!def:server'), isNotNull);
    });

    test('clearAll verwijdert alles', () {
      TimelineCache.setTimeline('!abc:server', FakeTimeline('!abc:server'));
      TimelineCache.setTimeline('!def:server', FakeTimeline('!def:server'));

      TimelineCache.clearAll();
      expect(TimelineCache.getTimeline('!abc:server'), isNull);
      expect(TimelineCache.getTimeline('!def:server'), isNull);
    });

    test('getTimeline na clearAll retourneert null', () {
      TimelineCache.setTimeline('!room:server', FakeTimeline('!room:server'));
      TimelineCache.clearAll();
      expect(TimelineCache.getTimeline('!room:server'), isNull);
    });

    test('LRU eviction bewaart recent opgevraagde timeline en annuleert oudste', () {
      final timelines = <FakeTimeline>[];
      for (var i = 0; i < 20; i++) {
        final t = FakeTimeline('!room$i:server');
        timelines.add(t);
        TimelineCache.setTimeline(t.roomId, t);
      }
      // Touch room 0 so room 1 becomes the least recently used.
      expect(TimelineCache.getTimeline('!room0:server'), same(timelines[0]));

      // Adding a 21st timeline should evict room 1 and cancel its subscriptions.
      final extra = FakeTimeline('!room20:server');
      TimelineCache.setTimeline(extra.roomId, extra);

      expect(TimelineCache.getTimeline('!room0:server'), same(timelines[0]));
      expect(TimelineCache.getTimeline('!room1:server'), isNull);
      expect(timelines[1].cancelCount, 1);
      expect(timelines[0].cancelCount, 0);
    });
  });
}
