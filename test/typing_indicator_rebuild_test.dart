// Regressietests voor de typing-indicator op Android.
//
// De m.typing-ephemeral verandert de sync-status niet; een widget die alleen
// op onSyncStatus luistert, blijft dus staan. Ook mag de indicator niet
// verdwijnen zodra er een 'laad nieuwere berichten'-knop staat.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String path) => File(path)
    .readAsStringSync()
    .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
    .split('\n')
    .map((line) {
      final index = line.indexOf('//');
      return index == -1 ? line : line.substring(0, index);
    })
    .join('\n');

void main() {
  test('de chatkop luistert ook op onSync voor typing-updates', () {
    final source = _code('lib/pages/chat/chat_app_bar_title.dart');
    expect(source, contains('StreamGroup.merge<Object>'));
    expect(source, contains('room.client.onSync.stream'));
  });

  test('de typing-indicator herbouwt op elke sync', () {
    final source = _code('lib/pages/chat/typing_indicators.dart');
    expect(source, contains('onSync.stream.rateLimit'));
    expect(
      source,
      isNot(contains("ephemeral?.any")),
      reason: 'het filter liet typing-updates zonder ephemeral-veld liggen',
    );
  });

  test('de indicator blijft zichtbaar naast de laad-knop', () {
    final source = _code('lib/pages/chat/chat_event_list.dart');
    final typingIndex = source.indexOf('TypingIndicators(controller)');
    final futureIndex = source.indexOf('timeline.canRequestFuture');
    expect(typingIndex, greaterThan(0));
    expect(futureIndex, greaterThan(typingIndex));
  });
}
