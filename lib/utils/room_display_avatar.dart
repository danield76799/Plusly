import 'package:matrix/matrix.dart';

/// De avatar die een kamer in de chatlijst hoort te tonen.
///
/// De kamer-avatar (`m.room.avatar`) heeft voorrang. Bridge-chats (WhatsApp,
/// Telegram) zetten hun profielfoto echter vaak alleen op de *gebruiker* — de
/// puppet van het andere netwerk — en niet op de kamer. De SDK-fallback in
/// `Room.avatar` vangt dat alleen op voor kamers die als direct-chat zijn
/// gemarkeerd (`m.direct`); brugkamers zijn dat meestal niet, met een
/// letter-avatar tot gevolg.
///
/// Deze helper valt daarom terug op de avatar van de chatpartner c.q. de
/// eerste deelnemer met een avatar, zodat een brug-DM dezelfde foto toont als
/// het netwerk waar hij vandaan komt.
Uri? roomDisplayAvatar(Room room) {
  // 1. Kamer-avatar, inclusief de DM-partner-fallback van de SDK.
  final avatar = room.avatar;
  if (avatar != null) return avatar;

  // 2. Eerste deelnemer met een avatar (puppets van bruggen). De eigen
  //    gebruiker wordt overgeslagen: die hoort nooit de avatar van een
  //    ander-gesprek te bepalen.
  final partners = <String>[
    if (room.directChatMatrixID != null) room.directChatMatrixID!,
    ...?room.summary.mHeroes,
  ];
  for (final id in partners) {
    if (id == room.client.userID) continue;
    final event = room.getState(EventTypes.RoomMember, id);
    final url = event?.content['avatar_url'] as String?;
    if (url != null) return Uri.tryParse(url);
  }

  // 3. Ultieme fallback: loop door alle deelnemers (alleen voor kleine kamers).
  if (room.getParticipants().length < 50) {
    for (final user in room.getParticipants()) {
      if (user.id == room.client.userID) continue;
      final event = room.getState(EventTypes.RoomMember, user.id);
      final url = event?.content['avatar_url'] as String?;
      if (url != null) return Uri.tryParse(url);
    }
  }
  return null;
}
