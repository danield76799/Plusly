import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/widgets/future_loading_dialog.dart';
import 'package:Pulsly/utils/localized_exception_extension.dart';

/// Gespreksacties (uitnodiging accepteren/weigeren, chat verlaten of opnieuw
/// aanmaken) los van de grote [ChatController]. Zo blijft `chat.dart` kleiner
/// en zijn deze acties afzonderlijk te testen.
class ChatRoomActions {
  const ChatRoomActions._();

  static Future<void> acceptInvite(BuildContext context, Room room) async {
    final result = await showFutureLoadingDialog(
      context: context,
      future: () async {
        final waitForRoom = room.client.waitForRoomInSync(room.id, join: true);
        await room.join();
        await waitForRoom;
      },
      exceptionContext: ExceptionContext.joinRoom,
    );
    if (result.error != null) return;
  }

  static Future<void> declineInvite(BuildContext context, Room room) async {
    await showFutureLoadingDialog(context: context, future: room.leave);
    if (!context.mounted) return;
    context.go('/rooms');
  }

  static Future<void> leaveChat(BuildContext context, Room room) async {
    final success = await showFutureLoadingDialog(
      context: context,
      future: room.leave,
    );
    if (success.error != null) return;
    if (!context.mounted) return;
    context.go('/rooms');
  }

  static Future<void> recreateChat(BuildContext context, Room room) async {
    final userId = room.directChatMatrixID;
    if (userId == null) {
      throw Exception(
        'Try to recreate a room with is not a DM room. This should not be possible from the UI!',
      );
    }
    await showFutureLoadingDialog(
      context: context,
      future: () => room.invite(userId),
    );
  }
}
