import 'package:matrix/matrix.dart';

import 'package:Pulsly/utils/room_display_avatar.dart';

/// Getypeerde snapshot van een chat voor de startscherm-cache.
///
/// De cache wordt gebruikt om direct bij het openen van de app een
/// herkenbare chatlijst te tonen, voordat de Matrix-SDK klaar is met
/// initialiseren. Een vast model voorkomt losse `Map<String, dynamic>`-
/// casts verspreid over de UI.
class CachedRoom {
  final String id;
  final String name;
  final String? avatarUrl;
  final String lastMessage;
  final int lastTimestamp;
  final bool unread;
  final int notificationCount;
  final bool isDirectChat;
  final bool isFavourite;
  final bool isMuted;

  const CachedRoom({
    required this.id,
    required this.name,
    this.avatarUrl,
    required this.lastMessage,
    required this.lastTimestamp,
    required this.unread,
    required this.notificationCount,
    required this.isDirectChat,
    required this.isFavourite,
    required this.isMuted,
  });

  factory CachedRoom.fromJson(Map<String, dynamic> json) {
    return CachedRoom(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '...',
      avatarUrl: json['avatarUrl'] as String?,
      lastMessage: json['lastMessage'] as String? ?? '',
      lastTimestamp: (json['lastTimestamp'] as num?)?.toInt() ?? 0,
      unread: json['unread'] as bool? ?? false,
      notificationCount: (json['notificationCount'] as num?)?.toInt() ?? 0,
      isDirectChat: json['isDirectChat'] as bool? ?? false,
      isFavourite: json['isFavourite'] as bool? ?? false,
      isMuted: json['isMuted'] as bool? ?? false,
    );
  }

  factory CachedRoom.fromRoom(Room room) {
    final lastEvent = room.lastEvent;
    return CachedRoom(
      id: room.id,
      name: room.getLocalizedDisplayname(),
      avatarUrl: roomDisplayAvatar(room)?.toString(),
      lastMessage: lastEvent?.body ?? '',
      lastTimestamp: (lastEvent?.originServerTs as int?) ?? 0,
      unread: room.isUnread,
      notificationCount: room.notificationCount,
      isDirectChat: room.isDirectChat,
      isFavourite: room.isFavourite,
      isMuted: room.pushRuleState != PushRuleState.notify,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'avatarUrl': avatarUrl,
        'lastMessage': lastMessage,
        'lastTimestamp': lastTimestamp,
        'unread': unread,
        'notificationCount': notificationCount,
        'isDirectChat': isDirectChat,
        'isFavourite': isFavourite,
        'isMuted': isMuted,
      };
}
