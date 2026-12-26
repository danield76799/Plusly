import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('SendLocationDialog waarschuwt bij openbare of grote groepen', () {
    final source = _stripComments(
      File('lib/pages/chat/send_location_dialog.dart').readAsStringSync(),
    );
    expect(source, contains('JoinRules.public'));
    expect(source, contains('mJoinedMemberCount'));
    expect(source, contains('Icons.warning_amber_rounded'));
  });

  test('SwipeToReply heeft rubber-band weerstand en easeOutCubic animatie', () {
    final source = _stripComments(
      File('lib/pages/chat/swipe_to_reply.dart').readAsStringSync(),
    );
    expect(source, contains('delta *= 0.35'));
    expect(source, contains('Curves.easeOutCubic'));
    expect(source, contains('iconScale'));
  });
}
