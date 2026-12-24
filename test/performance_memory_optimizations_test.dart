import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';

import 'package:Pulsly/utils/bridge_utils.dart';
import 'package:Pulsly/utils/sync_debugger.dart';

class _FakeClient implements Client {
  final StreamController<SyncStatusUpdate> statusController =
      StreamController<SyncStatusUpdate>.broadcast();
  final StreamController<SyncUpdate> syncController =
      StreamController<SyncUpdate>.broadcast();

  @override
  CachedStreamController<SyncStatusUpdate> get onSyncStatus =>
      _FakeCachedStreamController(statusController);

  @override
  CachedStreamController<SyncUpdate> get onSync =>
      _FakeCachedStreamController(syncController);

  @override
  String? get userID => '@tester:example.org';

  @override
  bool isLogged() => true;

  @override
  PresenceType? syncPresence = PresenceType.online;

  void close() {
    statusController.close();
    syncController.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCachedStreamController<T> implements CachedStreamController<T> {
  final StreamController<T> _controller;
  _FakeCachedStreamController(this._controller);

  @override
  Stream<T> get stream => _controller.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('SyncDebugger memory bounds & cleanup', () {
    late _FakeClient client;
    final debugger = SyncDebugger();

    setUp(() {
      debugger.stopMonitoring();
      debugger.clearLogs();
      client = _FakeClient();
    });

    tearDown(() {
      debugger.stopMonitoring();
      debugger.clearLogs();
      client.close();
    });

    test('caps syncLogs at 100 entries across sync updates', () async {
      debugger.startMonitoring(client);

      for (var i = 0; i < 150; i++) {
        client.syncController.add(SyncUpdate(nextBatch: 'batch_$i'));
      }
      await Future<void>.delayed(Duration.zero);

      expect(debugger.syncLogs.length, 100);
      expect(debugger.syncLogs.last['nextBatch'], 'batch_149');
      expect(debugger.syncLogs.first['nextBatch'], 'batch_50');
    });

    test('stopMonitoring cancels both onSync and onSyncStatus listeners', () async {
      debugger.startMonitoring(client);
      expect(client.syncController.hasListener, isTrue);
      expect(client.statusController.hasListener, isTrue);

      debugger.stopMonitoring();
      await Future<void>.delayed(Duration.zero);

      expect(client.syncController.hasListener, isFalse);
      expect(client.statusController.hasListener, isFalse);
    });
  });

  group('MessagePreviewCleaner hoisted regexes', () {
    test('strips bridge prefixes, leading punctuation, and extra spaces', () {
      expect(
        'Jeroen IJntema (WA):   Hallo   wereld'.sanitizePreview(),
        'Hallo wereld',
      );
      expect(
        '. (WA): ...  Test bericht'.sanitizePreview(),
        'Test bericht',
      );
      expect(''.sanitizePreview(), '');
    });
  });
}
