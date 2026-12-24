import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/widgets/matrix.dart';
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
    // Hiërarchie: actief > ongelezen > gewoon. Gemute chats blijven bewust
    // vlak; ze krijgen demping via tekstkleur en het bel-icoon.
    final accent = theme.colorScheme.primary;
    final backgroundColor = activeChat
        ? accent.withValues(alpha: 0.16)
        : isUnread
            ? accent.withValues(alpha: 0.07)
            : Colors.transparent;
    final displayname = room.getLocalizedDisplayname(
      MatrixLocals(L10n.of(context)),
    );
    // Strip bridge type suffixes like "(WA)", "(TG)", "(Telegram)" from displayname
    final cleanDisplayname = displayname
        .replaceAll(_bridgeSuffixRegex, '')
        .replaceAll(_bridgePrefixRegex, '');
    final filter = this.filter;
    if (filter != null && !displayname.toLowerCase().contains(filter)) {
      return const SizedBox.shrink();
    }

    final needLastEventSender = lastEvent == null
        ? false
        : room.getState(EventTypes.RoomMember, lastEvent.senderId) == null;

    const borderRadius = BorderRadius.all(Radius.circular(14.0));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      child: Material(
        borderRadius: borderRadius,
        clipBehavior: Clip.hardEdge,
        color: noBackgroundColor ? null : backgroundColor,
        child: Stack(
          children: [
            FutureBuilder(
          future: room.name.isEmpty || roomDisplayAvatar(room) == null
              ? room.loadHeroUsers()
              : null,
          builder: (context, _) => HoverBuilder(
            builder: (context, listTileHovered) => ListTile(
              visualDensity: VisualDensity.standard,
              minVerticalPadding: compactMode ? 4 : 9,
              minLeadingWidth: compactMode ? 30 : 50,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: compactMode ? 10 : 14),
              onLongPress: () => onLongPress?.call(context),
              leading: HoverBuilder(
                builder: (context, hovered) => AnimatedScale(
                  duration: FluffyThemes.animationDuration,
                  curve: FluffyThemes.animationCurve,
                  scale: hovered ? 1.1 : 1.0,
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Avatar(
                        mxContent: roomDisplayAvatar(room),
                        size: compactMode ? 30.0 : 49.0,
                        name: cleanDisplayname,
                        presenceUserId: directChatMatrixId,
                        presenceBackgroundColor: backgroundColor,
                        onTap: () => onLongPress?.call(context),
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
              title: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: Row(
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
                              fontSize: compactMode ? 13 : 15.5,
                              color: isMuted
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (room.isFavourite)
                          const Padding(
                            padding: EdgeInsets.only(left: 4.0),
                            child: Icon(
                              Icons.push_pin,
                              size: 14,
                              color: Colors.orangeAccent,
                            ),
                          ),
                        if (isMuted)
                          const Padding(
                            padding: EdgeInsets.only(left: 4.0),
                            child: Icon(
                              Icons.notifications_off_outlined,
                              size: 14,
                            ),
                          ),
                        if (room.isLowPriority)
                          Padding(
                            padding: const EdgeInsets.only(left: 4.0),
                            child: Icon(
                              Icons.low_priority,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!room.isSpace && room.membership != Membership.invite)
                    Padding(
                      padding: const EdgeInsets.only(left: 4.0),
                      // Geen vaste breedte meer: dan worden lange datums
                      // zoals "donderdag"/"zaterdag" afgekapt. De kolom
                      // groeit nu mee met de tekst (WhatsApp-stijl).
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Tijd mag nooit afbreken (bijv. "16:1/5"): alleen
                          // als het écht niet anders kan, mag deze krimpen.
                          Flexible(
                            fit: FlexFit.loose,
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
                                    : FontWeight.w500,
                                color: isUnread
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          UnreadBubble(
                            room: room,
                            unreadOverride: unread,
                            countOverride: effectiveCount,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              subtitle: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (typingText.isEmpty &&
                      ownMessage &&
                      room.lastEvent?.status.isSending == true) ...[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    ),
                    const SizedBox(width: 4),
                  ],
                  AnimatedContainer(
                    width: typingText.isEmpty ? 0 : 18,
                    clipBehavior: Clip.hardEdge,
                    decoration: const BoxDecoration(),
                    duration: FluffyThemes.animationDuration,
                    curve: FluffyThemes.animationCurve,
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.edit_outlined,
                      color: theme.colorScheme.secondary,
                      size: 14,
                    ),
                  ),
                  Expanded(
                    child: room.isSpace && room.membership == Membership.join
                        ? Text(
                            L10n.of(context).countChatsAndCountParticipants(
                              room.spaceChildren.length,
                              (room.summary.mJoinedMemberCount ?? 1),
                            ),
                            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : typingText.isNotEmpty
                        ? Text(
                            typingText,
                            style: TextStyle(color: theme.colorScheme.primary),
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
                            initialData: lastEvent?.calcLocalizedBodyFallback(
                                MatrixLocals(L10n.of(context)),
                                hideReply: true,
                                hideEdit: true,
                                plaintextBody: true,
                                removeMarkdown: true,
                                withSenderNamePrefix: true,
                            ),
                            builder: (context, snapshot) {
                              final previewText = room.membership == Membership.invite
                                  ? room
                                          .getState(
                                            EventTypes.RoomMember,
                                            room.client.userID!,
                                          )
                                          ?.content
                                          .tryGet<String>('reason') ??
                                      (isDirectChat
                                          ? L10n.of(context).newChatRequest
                                          : L10n.of(context).inviteGroupChat)
                                  : snapshot.data?.sanitizePreview() ??
                                      L10n.of(context).noMessagesYet;

                              final finalPreviewText = ownMessage
                                  ? previewText.replaceFirst('${L10n.of(context).you}: ', '')
                                  : previewText;

                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 2,
                                children: [
                                  if (room.membership == Membership.join &&
                                      ownMessage)
                                    Icon(
                                      lastEvent!.receipts
                                          .where(
                                            (receipt) =>
                                                receipt.user.id !=
                                                client.userID!,
                                          )
                                          .isNotEmpty
                                      ? Icons.done_all
                                      : Icons.done,
                                      size: 16,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  Flexible(
                                    child: Text(
                                      finalPreviewText,
                                      softWrap: false,
                                      maxLines: effectiveCount >= 1
                                          ? 2
                                          : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: compactMode ? 12.5 : 13.5,
                                        color: unread || room.hasNewMessages
                                            ? theme.colorScheme.onSurface
                                                .withValues(alpha: 0.9)
                                            : isMuted
                                                ? theme.colorScheme
                                                    .onSurfaceVariant
                                                    .withValues(alpha: 0.9)
                                                : theme.colorScheme
                                                    .onSurfaceVariant,
                                        decoration:
                                            room.lastEvent?.redacted == true
                                                ? TextDecoration.lineThrough
                                                : null,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                            ),
                          ),
                  SizedBox(width: 8),
                ],
              ),
              onTap: onTap,
              trailing: onForget == null
                  ? room.membership == Membership.invite
                        ? IconButton(
                            tooltip: L10n.of(context).decline,
                            icon: const Icon(Icons.delete_forever_outlined),
                            color: theme.colorScheme.error,
                            onPressed: () async {
                              final consent = await showOkCancelAlertDialog(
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
                top: 12,
                bottom: 12,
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
      ),
    );
  }
}