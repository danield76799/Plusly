import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('showReadReceiptAvatars setting is geregistreerd en schakelbaar in Stijl-instellingen', () {
    final keys = _stripComments(
      File('lib/config/setting_keys.dart').readAsStringSync(),
    );
    final view = _stripComments(
      File('lib/pages/settings_style/settings_style_view.dart').readAsStringSync(),
    );
    expect(keys, contains('showReadReceiptAvatars<bool>'));
    expect(view, contains('AppSettings.showReadReceiptAvatars'));
    expect(view, contains('L10n.of(context).showReadReceiptAvatars'));
  });

  test('MessageBubble toont MessageReadReceipts wanneer showReadReceiptAvatars aan staat', () {
    final bubble = _stripComments(
      File('lib/pages/chat/events/message_bubble.dart').readAsStringSync(),
    );
    expect(bubble, contains('AppSettings.showReadReceiptAvatars.value'));
    expect(bubble, contains('MessageReadReceipts('));
  });
}
