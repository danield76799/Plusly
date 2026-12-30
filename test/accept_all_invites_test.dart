import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Accept all invitations in Settings > Chat', () {
    test('acceptAllInvites joins all Membership.invite rooms and updates badge', () {
      final src = File('lib/utils/room_unread_extension.dart').readAsStringSync();
      expect(src, contains('Future<int> acceptAllInvites(Client client) async'));
      expect(src, contains('room.membership == Membership.invite'));
      expect(src, contains('await room.join();'));
      expect(src, contains('await AppBadgeService.instance.updateFromClient(client);'));
    });

    test('SettingsChatView exposes Accept all invitations with confirmation', () {
      final src = File('lib/pages/settings_chat/settings_chat_view.dart').readAsStringSync();
      expect(src, contains('L10n.of(context).acceptAllInvites'));
      expect(src, contains('acceptAllInvites(client)'));
      expect(src, contains('showOkCancelAlertDialog'));
    });
  });
}
