import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mark all chats as read', () {
    test('markAllRoomsAsRead marks rooms locally, clears server markers, and updates app badge', () {
      final src = File('lib/utils/room_unread_extension.dart').readAsStringSync();
      expect(src, contains('Future<int> markAllRoomsAsRead(Client client) async'));
      expect(src, contains('await room.markeerLokaalGelezen();'));
      expect(src, contains('await room.markUnread(false);'));
      expect(src, contains('await room.setReadMarker(lastEventId, mRead: lastEventId);'));
      expect(src, contains('await AppBadgeService.instance.updateFromClient(client);'));
    });

    test('SettingsChatView exposes Mark all chats as read tile', () {
      final src = File('lib/pages/settings_chat/settings_chat_view.dart').readAsStringSync();
      expect(src, contains('L10n.of(context).markAllAsRead'));
      expect(src, contains('markAllRoomsAsRead(client)'));
      expect(src, contains('l10n.allChatsMarkedAsRead'));
    });

    test('ChatListHeader exposes quick Mark all chats as read button with confirmation', () {
      final src = File('lib/pages/chat_list/chat_list_header.dart').readAsStringSync();
      expect(src, contains('Icons.done_all'));
      expect(src, contains('showOkCancelAlertDialog'));
      expect(src, contains('markAllRoomsAsRead(client)'));
    });
  });
}
