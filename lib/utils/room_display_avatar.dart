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
  //    Bridge-DM's zijn vaak niet als `m.direct` gemarkeerd en hebben soms
  //    een extra bridge-bot als lid; daarom tellen we alleen menselijke
  //    gesprekspartners naast jezelf.
  final participants = room.getParticipants();
  if (participants.isEmpty &&
      room.directChatMatrixID == null &&
      (room.summary.mHeroes?.isEmpty ?? true)) {
    return null;
  }
  final ownId = room.client.userID;
  final ownAvatarUrl = ownId != null
      ? room.getState(EventTypes.RoomMember, ownId)?.content['avatar_url']
            as String?
      : null;
  final otherParticipants = participants
      .where((user) {
        if (user.id == ownId) return false;
        if (isBridgeBotAccount(user.id)) return false;
        // De eigen WhatsApp-puppet is een tweede account met dezelfde
        // profielfoto; die mag niet als gesprekspartner tellen.
        final url = room
            .getState(EventTypes.RoomMember, user.id)
            ?.content['avatar_url'] as String?;
        return url == null || ownAvatarUrl == null || url != ownAvatarUrl;
      })
      .toList();
  final looksLikeDirectChat =
      room.isDirectChat || otherParticipants.length == 1;
  if (!looksLikeDirectChat) return null;

  // 3. Alleen voor 1-op-1 DM's: val terug op de directe gesprekspartner
  //    (sla jezelf, eventuele bridge-bots en je eigen avatar-URL over).
  final partners = <String>[
    if (room.directChatMatrixID != null) room.directChatMatrixID!,
    ...?room.summary.mHeroes,
    ...otherParticipants.map((user) => user.id),
  ];
  if (partners.isEmpty) return null;

  for (final id in partners) {
    if (id == ownId) continue;
    if (isBridgeBotAccount(id)) continue;
    final event = room.getState(EventTypes.RoomMember, id);
    final url = event?.content['avatar_url'] as String?;
    if (url != null && url.isNotEmpty && url != ownAvatarUrl) {
      return Uri.tryParse(url);
    }
  }

  return null;
}

/// Laadt de gegevens die [roomDisplayAvatar] nodig heeft.
///
/// Bridge-DM's hebben vaak geen `m.room.avatar` en geen heroes. De avatar
/// staat dan alleen op het profiel van de puppet. Zonder deze stap bleef de
/// chatlijst daardoor bij de letter-fallback hangen.
final Map<String, Future<void>> _avatarLoads = {};

Future<void> ensureRoomAvatarData(Room room) {
  if (roomDisplayAvatar(room) != null) return Future.value();
  final key = '${room.client.userID}/${room.id}';
  return _avatarLoads[key] ??= _loadRoomAvatarData(room);
}

Future<void> _loadRoomAvatarData(Room room) async {
  // Sommige (vooral bridge-)kamers hebben de m.room.avatar-state niet in de
  // lokale lazy-load-state. Vraag de volledige state één keer op.
  if (room.getState(EventTypes.RoomAvatar) == null) {
    try {
      final states = await room.client.getRoomState(room.id);
      for (final state in states) {
        room.setState(state);
      }
    } catch (e, s) {
      Logs().w('Room state voor avatar laden mislukt', e, s);
    }
    if (roomDisplayAvatar(room) != null) return;
  }

  // Hero-users laden (Matrix-DM's).
  await room.loadHeroUsers();
  if (roomDisplayAvatar(room) != null) return;

  // Bridge-DM: leden + profielen ophalen. Alleen voor kleine kamers, zodat
  // een grote groepschat niet onnodig honderden profielen opvraagt.
  if (room.getParticipants().length >= 50) return;
  final users = await room.requestParticipants();
  for (final user in users) {
    if (user.id == room.client.userID) continue;
    await room.requestUser(user.id, ignoreErrors: true);
    if (roomDisplayAvatar(room) != null) return;
  }
}
