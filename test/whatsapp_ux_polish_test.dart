import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('ChatListItem ondersteunt WhatsApp-stijl veegacties (pin & ongelezen)', () {
    final source = _stripComments(
      File('lib/pages/chat_list/chat_list_item.dart').readAsStringSync(),
    );
    expect(source, contains('Dismissible('));
    expect(source, contains('DismissDirection.startToEnd'));
    expect(source, contains('DismissDirection.endToStart'));
    expect(source, contains('room.setFavourite(!room.isFavourite)'));
    expect(source, contains('room.markUnread(markUnreadValue)'));
    expect(source, contains('return false;'));
  });

  test('MessageBubble toont inline tijdstip bij korte tekstberichten', () {
    final source = _stripComments(
      File('lib/pages/chat/events/message_bubble.dart').readAsStringSync(),
    );
    expect(source, contains('inlineStatus'));
    expect(source, contains('CrossAxisAlignment.end'));
    expect(source, contains('Flexible(child: contentWidget)'));
  });

  test('MessageBubble laat reactiepil over de onderrand van de bubbel vallen', () {
    final source = _stripComments(
      File('lib/pages/chat/events/message_bubble.dart').readAsStringSync(),
    );
    expect(source, contains('Transform.translate('));
    expect(source, contains('Offset(0, -8)'));
  });

  test('MessageContextMenu heeft standaard 6 WhatsApp-snelreacties in pilvorm', () {
    final source = _stripComments(
      File('lib/pages/chat/message_context_menu.dart').readAsStringSync(),
    );
    expect(source, contains("defaultQuickReactions"));
    expect(source, contains("'👍'"));
    expect(source, contains("'🙏'"));
    expect(source, contains('BorderRadius.circular(28)'));
  });
}
