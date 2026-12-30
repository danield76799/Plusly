import 'package:matrix/matrix.dart';

import 'package:Pulsly/utils/bridge_utils.dart';

/// De avatar die een kamer in de chatlijst hoort te tonen.
///
/// De kamer-avatar (`m.room.avatar`) heeft voorrang. Voor 1-op-1 DM's valt
/// deze helper terug op de directe gesprekspartner (`directChatMatrixID` of
/// `summary.mHeroes`), maar slaat altijd de eigen gebruiker, bridge-bots en
/// de eigen avatar-URL over. Groepschats zonder eigen groepsfoto krijgen een
/// letter-avatar in plaats van een willekeurig groepslid.
Uri? roomDisplayAvatar(Room room) {
  // 1. Kamer-avatar (`m.room.avatar`), inclusief de DM-partner-fallback van de SDK.
  final avatar = room.avatar;
  if (avatar != null && avatar.toString().isNotEmpty) return avatar;

  // 2. Groepschats zonder eigen groepsfoto krijgen een letter-avatar — nooit
  //    de profielfoto van een willekeurig lid of je eigen bridge-puppet.
  if (!room.isDirectChat) return null;

  // 3. Alleen voor 1-op-1 DM's: val terug op de directe gesprekspartner
  //    (sla jezelf, eventuele bridge-bots en je eigen avatar-URL over).
  final partners = <String>[
    if (room.directChatMatrixID != null) room.directChatMatrixID!,
    ...?room.summary.mHeroes,
  ];
  if (partners.isEmpty) return null;

  final ownId = room.client.userID;
  final ownAvatarUrl = ownId != null
      ? room.getState(EventTypes.RoomMember, ownId)?.content['avatar_url']
            as String?
      : null;

  for (final id in partners) {
    if (id == ownId) continue;
    if (isBridgeBot(id, room)) continue;
    final event = room.getState(EventTypes.RoomMember, id);
    final url = event?.content['avatar_url'] as String?;
    if (url != null && url.isNotEmpty && url != ownAvatarUrl) {
      return Uri.tryParse(url);
    }
  }

  return null;
}
