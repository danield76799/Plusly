import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat_list/unread_bubble.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:Pulsly/utils/room_status_extension.dart';
import 'package:Pulsly/utils/room_unread_extension.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import 'package:Pulsly/widgets/hover_builder.dart';
import 'package:Pulsly/utils/bridge_utils.dart';
import 'package:Pulsly/utils/fuzzy_search.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/widgets/matrix.dart';
import 'package:Pulsly/widgets/mxc_image.dart';
import 'package:Pulsly/widgets/whats_app_ticks.dart';
import '../../utils/date_time_extension.dart';
import '../../utils/room_display_avatar.dart';
import '../../widgets/avatar.dart';

enum ArchivedRoomAction { delete, rejoin }

class ChatListItem extends StatelessWidget {
  final Room room;
  final Room? space;
  final bool noBackgroundColor;
  final bool activeChat;
  final bool firstElement;
  final bool lastElement;
  final void Function(BuildContext context)? onLongPress;
  final void Function()? onForget;
  final void Function() onTap;
  final String? filter;
  final bool compactMode;

  const ChatListItem(
    this.room, {
    this.activeChat = false,
    this.noBackgroundColor = false,
    required this.onTap,
    this.onLongPress,
    this.onForget,
    this.filter,
    this.space,
    this.firstElement = false,
    this.lastElement = false,
    this.compactMode = false,
    super.key,
  });

  /// Bouwt het netwerk-icoontje van een brugkamer. Geeft null terug voor
  /// gewone Matrix-chats: die krijgen geen badge, zodat het icoontje echt
  /// betekent "dit komt van een ander netwerk".
  Widget? _buildBridgeIcon(BuildContext context, String? type) {
    if (type == null) return null;
    final svg = getBridgeTypeSvg(type);
    if (svg != null) {
      return SvgPicture.asset(
        svg,
        width: 16,
        height: 16,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(
          getBridgeTypeColor(type),
          BlendMode.srcIn,
        ),
      );
    }
    return Icon(
      getBridgeTypeIcon(type),
      size: 16,
      color: getBridgeTypeColor(type),
    );
  }

  static final _bridgeSuffixRegex = RegExp(
    r'\s*\((WA|TG|Signal|Discord|Slack|Matrix|Telegram|WhatsApp)\)\s*$',
  );
  static final _bridgePrefixRegex = RegExp(
    r'^(Telegram|WhatsApp|Signal|Discord|Matrix)\s+',
  );

  void _showAvatarPreviewDialog(
    BuildContext context,
    String displayName,
    Uri? avatarUri,
  ) {
    final theme = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: SizedBox(
          width: 280,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 280,
                height: 280,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (avatarUri != null)
                      MxcImage(
                        uri: avatarUri,
                        width: 280,
                        height: 280,
                        fit: BoxFit.cover,
                        isThumbnail: false,
                      )
                    else
                      Container(
                        color: theme.colorScheme.primaryContainer,
                        alignment: Alignment.center,
                        child: Avatar(
                          mxContent: null,
                          name: displayName,
                          size: 120,
                        ),
                      ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        color: Colors.black.withValues(alpha: 0.45),
                        child: Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                color: theme.colorScheme.surface,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: L10n.of(context).chats,
                      icon: Icon(
                        Icons.chat_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        onTap();
                      },
                    ),
                    IconButton(
                      tooltip: L10n.of(context).chatDetails,
                      icon: Icon(
                        Icons.info_outline,
                        color: theme.colorScheme.primary,
                      ),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        context.go('/rooms/${room.id}/details');
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = Matrix.of(context).client;
    final theme = Theme.of(context);

    final isMuted = room.pushRuleState != PushRuleState.notify;
    final typingText = room.getLocalizedTypingText(context);
    final lastEvent = room.lastEvent;
    final ownMessage = lastEvent?.senderId == room.client.userID;
    final unread = room.isEffectivelyUnreadSync;
    final effectiveCount = room.effectiveNotificationCountSync;
    final directChatMatrixId = room.directChatMatrixID;
    final isDirectChat = directChatMatrixId != null;
    // Het netwerk waar deze chat vandaan komt (null = gewone Matrix-chat).
    final bridgeType = getBridgeType(room);
    final isUnread = unread || room.hasNewMessages;
    // WhatsApp-stijl: vlakke rijen zonder gekleurde kaart-achtergrond; alleen
    // de geselecteerde chat in kolommodus krijgt een subtiele markering.
    final accent = theme.colorScheme.primary;
    final backgroundColor = activeChat
        ? accent.withValues(alpha: 0.14)
        : Colors.transparent;
    final displayname = room.getLocalizedDisplayname(
      MatrixLocals(L10n.of(context)),
    );
    // Strip bridge type suffixes like "(WA)", "(TG)", "(Telegram)" from displayname
    final cleanDisplayname = displayname
        .replaceAll(_bridgeSuffixRegex, '')
        .replaceAll(_bridgePrefixRegex, '');
    final filter = this.filter;
    if (filter != null &&
        filter.isNotEmpty &&
        !FuzzyQuery(filter).matches(displayname)) {
      return const SizedBox.shrink();
    }

    final needLastEventSender = lastEvent == null
        ? false
        : room.getState(EventTypes.RoomMember, lastEvent.senderId) == null;
    final hasBeenReadByOther =
        lastEvent != null &&
        lastEvent.receipts
            .where((receipt) => receipt.user.id != client.userID!)
            .isNotEmpty;

    final rowContent = Material(
      color: noBackgroundColor ? null : backgroundColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              FutureBuilder(
                future: room.name.isEmpty || roomDisplayAvatar(room) == null
                    ? ensureRoomAvatarData(room)
                    : null,
                builder: (context, _) => HoverBuilder(
                  builder: (context, listTileHovered) => ListTile(
                    visualDensity: VisualDensity.standard,
                    minVerticalPadding: compactMode ? 4 : 10,
                    minLeadingWidth: compactMode ? 30 : 50,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: compactMode ? 12 : 16,
                    ),
                    onLongPress: () => onLongPress?.call(context),
                    leading: HoverBuilder(
                      builder: (context, hovered) => AnimatedScale(
                        duration: FluffyThemes.animationDuration,
                        curve: FluffyThemes.animationCurve,
                        scale: hovered ? 1.06 : 1.0,
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            Avatar(
                              mxContent: roomDisplayAvatar(room),
                              size: compactMode ? 32.0 : 49.0,
                              name: cleanDisplayname,
                              presenceUserId: directChatMatrixId,
                              presenceBackgroundColor: backgroundColor,
                              onTap: () => _showAvatarPreviewDialog(
                                context,
                                cleanDisplayname,
                                roomDisplayAvatar(room),
                              ),
                            ),
                            if (bridgeType != null)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: theme.colorScheme.surface,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Tooltip(
                                    message:
                                        'Netwerk: ${getBridgeTypeLabel(bridgeType)}\n'
                                        '${bridgeDetectionSignal(room) ?? 'onbekend signaal'}',
                                    child: _buildBridgeIcon(context, bridgeType),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // WhatsApp bovenste regel: alleen naam (links) en tijdstip (rechts).
                    title: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            cleanDisplayname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: TextStyle(
                              fontWeight: isUnread
                                  ? FontWeight.w700
                                  : isMuted
                                      ? FontWeight.w500
                                      : FontWeight.w600,
                              fontSize: compactMode ? 13.5 : 16,
                              color: isMuted
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (!room.isSpace &&
                            room.membership != Membership.invite)
                          Padding(
                            padding: const EdgeInsets.only(left: 8.0),
                            child: Text(
                              room.latestEventReceivedTime.localizedTimeShort(
                                context,
                              ),
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.fade,
                              style: TextStyle(
                                fontSize: compactMode ? 11 : 12,
                                fontWeight: isUnread
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: isUnread
                                    ? theme.whatsAppBadgeColor
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                    // WhatsApp onderste regel: vinkjes + preview (links),
                    // mute / pin / groene ongelezen-badge (rechts).
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          if (typingText.isEmpty &&
                              ownMessage &&
                              room.lastEvent?.status.isSending == true) ...[
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator.adaptive(
                                strokeWidth: 2,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: room.isSpace &&
                                    room.membership == Membership.join
                                ? Text(
                                    L10n.of(context)
                                        .countChatsAndCountParticipants(
                                      room.spaceChildren.length,
                                      (room.summary.mJoinedMemberCount ?? 1),
                                    ),
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : typingText.isNotEmpty
                                ? Text(
                                    typingText,
                                    style: TextStyle(
                                      color: theme.whatsAppBadgeColor,
                                      fontWeight: FontWeight.w500,
                                      fontSize: compactMode ? 12.5 : 13.5,
                                    ),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : FutureBuilder(
                                    key: ValueKey(
                                      '${lastEvent?.eventId}_${lastEvent?.type}_${lastEvent?.redacted}',
                                    ),
                                    future: needLastEventSender
                                        ? lastEvent.calcLocalizedBody(
                                            MatrixLocals(L10n.of(context)),
                                            hideReply: true,
                                            hideEdit: true,
                                            plaintextBody: true,
                                            removeMarkdown: true,
                                            withSenderNamePrefix: true,
                                          )
                                        : null,
                                    initialData: lastEvent
                                        ?.calcLocalizedBodyFallback(
                                      MatrixLocals(L10n.of(context)),
                                      hideReply: true,
                                      hideEdit: true,
                                      plaintextBody: true,
                                      removeMarkdown: true,
                                      withSenderNamePrefix: true,
                                    ),
                                    builder: (context, snapshot) {
                                      final previewText = room.membership ==
                                              Membership.invite
                                          ? room
                                                  .getState(
                                                    EventTypes.RoomMember,
                                                    room.client.userID!,
                                                  )
                                                  ?.content
                                                  .tryGet<String>('reason') ??
                                              (isDirectChat
                                                  ? L10n.of(context)
                                                      .newChatRequest
                                                  : L10n.of(context)
                                                      .inviteGroupChat)
                                          : snapshot.data?.sanitizePreview() ??
                                              L10n.of(context).noMessagesYet;

                                      final finalPreviewText = ownMessage
                                          ? previewText.replaceFirst(
                                              '${L10n.of(context).you}: ',
                                              '',
                                            )
                                          : previewText;

                                      return Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (room.membership ==
                                                  Membership.join &&
                                              ownMessage &&
                                              lastEvent != null &&
                                              !lastEvent.status.isSending) ...[
                                            WhatsAppTicks(
                                              doubleTick: hasBeenReadByOther,
                                              color: hasBeenReadByOther
                                                  ? theme.readReceiptBlue
                                                  : theme.colorScheme
                                                      .onSurfaceVariant,
                                              height: 11,
                                            ),
                                            const SizedBox(width: 4),
                                          ],
                                          Flexible(
                                            child: Text(
                                              finalPreviewText,
                                              softWrap: false,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: compactMode
                                                    ? 12.5
                                                    : 14,
                                                color: unread ||
                                                        room.hasNewMessages
                                                    ? theme
                                                        .colorScheme.onSurface
                                                        .withValues(alpha: 0.9)
                                                    : theme.colorScheme
                                                        .onSurfaceVariant,
                                                decoration:
                                                    room.lastEvent?.redacted ==
                                                            true
                                                        ? TextDecoration
                                                            .lineThrough
                                                        : null,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                          ),
                          if (!room.isSpace &&
                              room.membership != Membership.invite) ...[
                            if (isMuted)
                              Padding(
                                padding: const EdgeInsets.only(left: 6.0),
                                child: Icon(
                                  Icons.notifications_off_outlined,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (room.isFavourite)
                              Padding(
                                padding: const EdgeInsets.only(left: 6.0),
                                child: Transform.rotate(
                                  angle: 0.75,
                                  child: Icon(
                                    Icons.push_pin_outlined,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (room.isLowPriority)
                              Padding(
                                padding: const EdgeInsets.only(left: 6.0),
                                child: Icon(
                                  Icons.low_priority,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (unread ||
                                room.hasNewMessages ||
                                room.markedUnread)
                              Padding(
                                padding: const EdgeInsets.only(left: 6.0),
                                child: UnreadBubble(
                                  room: room,
                                  unreadOverride: unread,
                                  countOverride: effectiveCount,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    onTap: onTap,
                    trailing: onForget == null
                        ? room.membership == Membership.invite
                              ? IconButton(
                                  tooltip: L10n.of(context).decline,
                                  icon: const Icon(
                                    Icons.delete_forever_outlined,
                                  ),
                                  color: theme.colorScheme.error,
                                  onPressed: () async {
                                    final consent =
                                        await showOkCancelAlertDialog(
                                      context: context,
                                      title: L10n.of(context).decline,
                                      message: L10n.of(context).areYouSure,
                                      okLabel: L10n.of(context).yes,
                                      isDestructive: true,
                                    );
                                    if (consent != OkCancelResult.ok) return;
                                    if (!context.mounted) return;
                                    await showFutureLoadingDialog(
                                      context: context,
                                      future: room.leave,
                                    );
                                  },
                                )
                              : null
                        : IconButton(
                            icon: const Icon(Icons.delete_outlined),
                            onPressed: onForget,
                          ),
                  ),
                ),
              ),
              if (activeChat)
                Positioned(
                  left: 0,
                  top: 8,
                  bottom: 8,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (!lastElement)
            Divider(
              height: 0.5,
              thickness: 0.5,
              indent: compactMode ? 54 : 76,
              endIndent: 16,
              color: theme.dividerColor.withValues(alpha: 0.5),
            ),
        ],
      ),
    );

    if (room.membership != Membership.join || onForget != null) {
      return rowContent;
    }

    return Dismissible(
      key: ValueKey('chat_swipe_${room.id}'),
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.28,
        DismissDirection.endToStart: 0.28,
      },
      background: Container(
        color: theme.colorScheme.primary,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              room.isFavourite ? Icons.push_pin_outlined : Icons.push_pin,
              color: theme.colorScheme.onPrimary,
            ),
            const SizedBox(width: 8),
            Text(
              room.isFavourite
                  ? L10n.of(context).unpin
                  : L10n.of(context).pin,
              style: TextStyle(
                color: theme.colorScheme.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        color: theme.colorScheme.secondary,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              room.markedUnread
                  ? L10n.of(context).markAsRead
                  : L10n.of(context).markAsUnread,
              style: TextStyle(
                color: theme.colorScheme.onSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              room.markedUnread
                  ? Icons.mark_chat_read_outlined
                  : Icons.mark_chat_unread_outlined,
              color: theme.colorScheme.onSecondary,
            ),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        HapticFeedback.mediumImpact();
        if (direction == DismissDirection.startToEnd) {
          await showFutureLoadingDialog(
            context: context,
            future: () => room.setFavourite(!room.isFavourite),
          );
        } else if (direction == DismissDirection.endToStart) {
          final markUnreadValue = !room.markedUnread;
          await showFutureLoadingDialog(
            context: context,
            future: () => room.markUnread(markUnreadValue),
          );
          if (!markUnreadValue) {
            unawaited(room.markeerLokaalGelezen());
          }
        }
        return false;
      },
      child: rowContent,
    );
  }
}