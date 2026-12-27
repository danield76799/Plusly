import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('_needsDateSeparator vergelijkt met het oudere bericht (index + 1) in omgekeerde lijst', () {
    final source = _stripComments(
      File('lib/pages/chat/chat_event_list.dart').readAsStringSync(),
    );
    expect(source, contains('if (index >= events.length - 1) return true;'));
    expect(source, contains('final older = events[index + 1];'));
    expect(source, isNot(contains('if (index <= 0) return true;')));
  });
}
