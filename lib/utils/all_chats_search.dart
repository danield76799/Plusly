import 'package:matrix/matrix.dart';

/// Resultaat van een server-zoekopdracht (/client/v3/search).
class RoomMessageSearchResult {
  final List<Event> events;
  final String? nextBatch;

  const RoomMessageSearchResult({required this.events, this.nextBatch});
}

/// Zoek berichten in ALLE kamers tegelijk via de server-API
/// (`POST /client/v3/search`, categorie room_events).
///
/// In tegenstelling tot de lokale speurtocht in chat_list.dart doorzoekt dit
/// de volledige servergeschiedenis — ook van kamers die je nog niet geladen
/// hebt — en decrypt de resultaten. Handig voor "in welk gesprek stond die
/// link ook alweer?".
///
/// [rooms] beperkt de zoekopdracht tot de gegeven kambresultaten
/// (room_id's); bij null zoekt de server in alle kamers.
Future<RoomMessageSearchResult> searchAllRoomMessages(
  Client client,
  String searchTerm, {
  List<String>? rooms,
  String? nextBatch,
  int limit = 20,
}) async {
  final searchCategories = {
    'room_events': {
      'search_term': searchTerm,
      'keys': ['content.body'],
      if (rooms != null) 'filter': {'rooms': rooms},
      'order_by': 'recent',
      'event_context': {'before_limit': 0, 'after_limit': 0, 'include_profile': false},
    },
  };
  final response = await client.request(
    RequestType.POST,
    '/client/v3/search',
    data: {
      'search_categories': searchCategories,
      if (nextBatch case final batch) 'next_batch': batch,
    },
  );
  final data = response as Map<String, dynamic>;
  final results = (data['search_categories']?['room_events']?['results']
          as List<dynamic>?) ??
      const [];
  final events = <Event>[];
  for (final r in results) {
    final result = r as Map<String, dynamic>;
    final roomId = result['room_id'] as String?;
    if (roomId == null) continue;
    final room = client.getRoomById(roomId);
    if (room == null) continue; // kamer onbekend (bijv. niet lid)
    final raw = result['result'];
    if (raw is! Map<String, dynamic>) continue;
    try {
      var event = Event.fromMatrixEvent(MatrixEvent.fromJson(raw), room);
      // Geëxporteerde resultaten zijn versleuteld; decrypt best-effort.
      if (event.type == EventTypes.Encrypted) {
        event = await client.encryption?.decryptRoomEvent(event) ?? event;
      }
      events.add(event);
    } catch (_) {
      // Eén onleesbaar resultaat mag de hele zoekopdracht niet breken.
    }
  }
  return RoomMessageSearchResult(
    events: events,
    nextBatch: data['next_batch'] as String?,
  );
}
