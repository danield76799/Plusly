// Regressietests voor het sneller laden van het Archief:
// 1. loadArchiveWithTimeline() sluit actieve kamers (notRooms), presence,
//    account_data en ephemeral uit en vraagt max 1 timeline-event op.
// 2. ArchiveController cachet zowel de lopende Future als het resultaat in
//    geheugen en ondersteunt pull-to-refresh in ArchiveView.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String pad) {
  final c = File(pad).readAsStringSync();
  final zonderBlok = c.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  return zonderBlok
      .split('\n')
      .map((r) => r.replaceAll(RegExp(r'//.*$', multiLine: true), ''))
      .join('\n');
}

void main() {
  test('loadArchiveWithTimeline gebruikt een uitgekleed sync-filter', () {
    final sdk = _code('third_party/matrix-dart-sdk/lib/src/client.dart');
    final start = sdk.indexOf('Future<List<ArchivedRoom>> loadArchiveWithTimeline()');
    expect(start, greaterThan(0));
    final blok = sdk.substring(start, start + 1200);

    expect(
      blok.contains('notRooms:'),
      isFalse,
      reason: 'notRooms in inline GET /sync?filter=... veroorzaakt HTTP 414 bij veel kamers',
    );
    expect(blok.contains("presence: EventFilter(notTypes: ['*'])"), isTrue);
    expect(blok.contains("accountData: EventFilter(notTypes: ['*'])"), isTrue);
    expect(blok.contains("ephemeral: StateFilter(notTypes: ['*'])"), isTrue);
    expect(blok.contains('timeline: StateFilter(limit: 1)'), isTrue);
  });

  test('ArchiveController cachet Future en lijst en ArchiveView heeft pull-to-refresh', () {
    final controller = _code('lib/pages/archive/archive.dart');
    final view = _code('lib/pages/archive/archive_view.dart');

    expect(controller.contains('_archiveFuture'), isTrue);
    expect(controller.contains('_cachedArchiveByUser'), isTrue);
    expect(controller.contains('Future<void> refreshArchive()'), isTrue);
    expect(view.contains('RefreshIndicator.adaptive('), isTrue);
    expect(view.contains('onRefresh: controller.refreshArchive'), isTrue);
  });
}
