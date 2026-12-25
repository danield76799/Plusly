import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('_FloatingDateChip gebruikt pilvorm met schaduw in chat_view.dart', () {
    final source = _stripComments(
      File('lib/pages/chat/chat_view.dart').readAsStringSync(),
    );
    expect(source, contains('class _FloatingDateChip'));
    expect(source, contains('elevation: 2'));
    expect(source, contains('BorderRadius.circular(16)'));
  });

  test('ForwardedBadge ondersteunt zowel m.forwarded als MSC4553', () {
    final source = _stripComments(
      File('lib/pages/chat/events/forwarded_badge.dart').readAsStringSync(),
    );
    expect(source, contains("'m.forwarded'"));
    expect(source, contains("'org.matrix.msc4553.forwarded'"));
  });

  test('ChatSearchController behoudt resultaten bij tabwissel en checkt mounted', () {
    final source = _stripComments(
      File('lib/pages/chat_search/chat_search_page.dart').readAsStringSync(),
    );
    expect(source, contains('tabController.indexIsChanging'));
    expect(source, contains('if (!mounted) return;'));
    expect(source, contains('files.isEmpty && !filesEndReached'));
  });
}
