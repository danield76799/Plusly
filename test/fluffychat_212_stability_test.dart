import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('MessageContent stript dubbele reply-fallback in platte tekst', () {
    final source = _stripComments(
      File('lib/pages/chat/events/message_content.dart').readAsStringSync(),
    );
    expect(source, contains('event.inReplyToEventId() != null'));
    expect(source, contains(r"RegExp(r'^(?:>[^\n]*\n)+\s*')"));
  });

  test('__AnimateInState checkt mounted vóór setState', () {
    final source = _stripComments(
      File('lib/pages/chat/events/message_bubble.dart').readAsStringSync(),
    );
    expect(source, contains('if (mounted) setState(() => _animationFinished = true);'));
  });

  test('ChatController vangt fouten bij read-marker history en checkt mounted in scrollToEventId', () {
    final source = _stripComments(
      File('lib/pages/chat/chat.dart').readAsStringSync(),
    );
    expect(source, contains("Unable to load history for read marker"));
    expect(source, contains('if (!mounted || timeline == null) return;'));
  });
}
