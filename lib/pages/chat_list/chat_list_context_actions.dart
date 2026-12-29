part of 'chat_list.dart';

extension ChatListContextActions on ChatListController {

  void chatContextAction(
    Room room,
    BuildContext posContext, [
    Room? space,
  ]) async {
    final overlay =
        Overlay.of(posContext).context.findRenderObject() as RenderBox;

    final button = posContext.findRenderObject() as RenderBox;

    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(const Offset(0, -65), ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero) + const Offset(-50, 0),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );

    final displayname = room.getLocalizedDisplayname(
      MatrixLocals(L10n.of(context)),
    );

    final spacesWithPowerLevels = room.client.rooms
        .where(
          (space) =>
              space.isSpace &&
              space.canChangeStateEvent(EventTypes.SpaceChild) &&
              !space.spaceChildren.any((c) => c.roomId == room.id),
        )
        .toList();

    final action = await showMenu<ChatContextAction>(
      context: posContext,
      position: position,
      items: [
        PopupMenuItem(
          value: ChatContextAction.open,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!AppSettings.hideAvatarsInInvites.value ||
                  room.membership != Membership.invite)
                Avatar(
                  mxContent: room.avatar,
                  size: Avatar.defaultSize / 2,
                  name: displayname,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayname,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  overflow: .ellipsis,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        if (space != null)
          PopupMenuItem(
            value: ChatContextAction.goToSpace,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!AppSettings.hideAvatarsInInvites.value ||
                    room.membership != Membership.invite)
                  Avatar(
                    mxContent: space.avatar,
                    size: Avatar.defaultSize / 2,
                    name: space.getLocalizedDisplayname(),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    L10n.of(context).goToSpace(space.getLocalizedDisplayname()),
                  ),
                ),
              ],
            ),
          ),
        if (room.membership == Membership.join) ...[
          PopupMenuItem(
            value: ChatContextAction.mute,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  room.pushRuleState == PushRuleState.notify
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_off,
                ),
                const SizedBox(width: 12),
                Text(
                  room.pushRuleState == PushRuleState.notify
                      ? L10n.of(context).muteChat
                      : L10n.of(context).unmuteChat,
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: ChatContextAction.markUnread,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  room.markedUnread
                      ? Icons.mark_as_unread
                      : Icons.mark_as_unread_outlined,
                ),
                const SizedBox(width: 12),
                Text(
                  room.markedUnread
                      ? L10n.of(context).markAsRead
                      : L10n.of(context).markAsUnread,
                ),
              ],
            ),
          ),
          if (!room.isLowPriority)
            PopupMenuItem(
              value: ChatContextAction.favorite,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    room.isFavourite ? Icons.push_pin : Icons.push_pin_outlined,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    room.isFavourite
                        ? L10n.of(context).unpin
                        : L10n.of(context).pin,
                  ),
                ],
              ),
            ),
          PopupMenuItem(
            value: ChatContextAction.lowPriority,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  room.isLowPriority
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
                const SizedBox(width: 12),
                Text(
                  room.isLowPriority
                      ? L10n.of(context).unarchiveChat
                      : L10n.of(context).archiveChat,
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: ChatContextAction.snooze,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  ChatSnoozeService.isSnoozed(room.id)
                      ? Icons.notifications_active_outlined
                      : Icons.snooze,
                ),
                const SizedBox(width: 12),
                Text(
                  ChatSnoozeService.isSnoozed(room.id)
                      ? L10n.of(context).unsnoozeChat
                      : L10n.of(context).snoozeChat,
                ),
              ],
            ),
          ),
          if (spacesWithPowerLevels.isNotEmpty)
            PopupMenuItem(
              value: ChatContextAction.addToSpace,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.group_work_outlined),
                  const SizedBox(width: 12),
                  Text(L10n.of(context).addToSpace),
                ],
              ),
            ),
        ],
        if (room.membership == Membership.invite)
          PopupMenuItem(
            value: ChatContextAction.join,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Text(
                  L10n.of(context).accept,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        if (room.isDirectChat || room.membership == Membership.invite)
          PopupMenuItem(
            value: ChatContextAction.block,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.block_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 12),
                Text(
                  L10n.of(context).block,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ),
          ),
        PopupMenuItem(
          value: ChatContextAction.leave,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.delete_outlined,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 12),
              Text(
                room.membership == Membership.invite
                    ? L10n.of(context).delete
                    : L10n.of(context).leave,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (action == null) return;
    if (!mounted) return;

    switch (action) {
      case ChatContextAction.join:
        final joinResult = await showFutureLoadingSnackbar(
          context: context,
          future: () async {
            final waitForRoom = room.client.waitForRoomInSync(
              room.id,
              join: true,
            );
            await room.join();
            await waitForRoom;
          },
          exceptionContext: ExceptionContext.joinRoom,
        );
        if (joinResult.error != null) return;
        return;
      case ChatContextAction.open:
        onChatTap(room);
        return;
      case ChatContextAction.goToSpace:
        setActiveSpace(space!.id);
        return;
      case ChatContextAction.favorite:
        await showFutureLoadingSnackbar(
          context: context,
          future: () => room.setFavourite(!room.isFavourite),
        );
        return;
      case ChatContextAction.lowPriority:
        await showFutureLoadingSnackbar(
          context: context,
          future: () async {
            final archive = !room.isLowPriority;
            if (archive && room.isFavourite) {
              await room.setFavourite(false);
            }
            await room.setLowPriority(archive);
          },
        );
        return;
      case ChatContextAction.snooze:
        await showSnoozeChatSheet(context, room);
        return;
      case ChatContextAction.markUnread:
        final nieuwWaarde = !room.markedUnread;
        await showFutureLoadingSnackbar(
          context: context,
          future: () => room.markUnread(nieuwWaarde),
        );
        if (!nieuwWaarde) {
          unawaited(room.markeerLokaalGelezen());
        }
        return;
      case ChatContextAction.mute:
        await showFutureLoadingSnackbar(
          context: context,
          future: () => room.setPushRuleState(
            room.pushRuleState == PushRuleState.notify
                ? PushRuleState.mentionsOnly
                : PushRuleState.notify,
          ),
        );
        return;
      case ChatContextAction.leave:
        final confirmed = await showOkCancelAlertDialog(
          context: context,
          title: L10n.of(context).areYouSure,
          message: L10n.of(context).archiveRoomDescription,
          okLabel: L10n.of(context).leave,
          cancelLabel: L10n.of(context).cancel,
          isDestructive: true,
        );
        if (confirmed == OkCancelResult.cancel) return;
        if (!mounted) return;

        await showFutureLoadingSnackbar(context: context, future: room.leave);

        return;
      case ChatContextAction.addToSpace:
        final space = await showModalActionPopup(
          context: context,
          title: L10n.of(context).space,
          actions: spacesWithPowerLevels
              .map(
                (space) => AdaptiveModalAction(
                  value: space,
                  label: space.getLocalizedDisplayname(
                    MatrixLocals(L10n.of(context)),
                  ),
                ),
              )
              .toList(),
        );
        if (!mounted) return;
        if (space == null) return;
        await showFutureLoadingSnackbar(
          context: context,
          future: () => space.setSpaceChild(room.id),
        );
      case ChatContextAction.block:
        final userId = room
            .getState(EventTypes.RoomMember, room.client.userID!)
            ?.senderId;
        context.go('/rooms/settings/security/ignorelist', extra: userId);
    }
  }
}
