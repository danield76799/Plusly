import 'package:flutter/material.dart';

import 'package:Pulsly/models/cached_room.dart';
import 'package:Pulsly/utils/date_time_extension.dart';
import 'package:Pulsly/widgets/avatar.dart';

/// Displays a chat list item from cached data while the Matrix SDK is still
/// loading. Visually matches [ChatListItem] but uses the cached snapshot.
class CachedChatListItem extends StatelessWidget {
  final CachedRoom room;
  final void Function()? onTap;

  const CachedChatListItem({
    super.key,
    required this.room,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timestamp = room.lastTimestamp > 0 ? room.lastTimestamp : null;

    return ListTile(
      visualDensity: const VisualDensity(vertical: -0.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      onTap: onTap,
      leading: Avatar(
        mxContent:
            room.avatarUrl != null ? Uri.tryParse(room.avatarUrl!) : null,
        size: Avatar.defaultSize,
        name: room.name,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              room.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (room.isMuted)
            const Padding(
              padding: EdgeInsets.only(left: 4.0),
              child: Icon(Icons.notifications_off_outlined, size: 16),
            ),
          if (room.isFavourite)
            Padding(
              padding: EdgeInsets.only(
                right: room.notificationCount > 0 ? 4.0 : 0.0,
              ),
              child: Icon(
                Icons.push_pin,
                size: 16,
                color: theme.colorScheme.primary,
              ),
            ),
          if (timestamp != null)
            Padding(
              padding: const EdgeInsets.only(left: 4.0),
              child: Text(
                DateTime.fromMillisecondsSinceEpoch(timestamp)
                    .localizedTimeShort(context),
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      subtitle: Row(
        children: [
          Expanded(
            child: Text(
              room.lastMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (room.notificationCount > 0 || room.unread)
            UnreadBadge(
              count: room.notificationCount,
              unread: room.unread,
            ),
        ],
      ),
    );
  }
}

class UnreadBadge extends StatelessWidget {
  final int count;
  final bool unread;

  const UnreadBadge({
    super.key,
    required this.count,
    required this.unread,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 0 ? count.toString() : '',
        style: TextStyle(
          color: theme.colorScheme.onPrimary,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
