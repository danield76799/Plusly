import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regressietests voor de verbeterde zoekfunctie.
///
/// Waarom: drie dingen waren stil kapot of Communeal:
/// 1. Globale berichtzoekresultaten werden gezocht (chat_list.dart) maar
///    NOOIT getoond in de chatlijst.
/// 2. De chat-zoekpagina zocht pas bij Enter, niet live terwijl je typt.
/// 3. De globale zoekopdracht doorzocht alleen de lokale cache — berichten
///    in nog niet geladen kamers waren onvindbaar.

void main() {
  group('globale berichtzoekresultaten worden getoond', () {
    test('chat_list_body rendert een sectie met resultaten', () {
      final body =
          File('lib/pages/chat_list/chat_list_body.dart').readAsStringSync();
      expect(body, contains('controller.allMessagesSearchResult'),
          reason: 'de resultaten moeten in de lijst verschijnen');
      expect(body, contains('_GlobalMessageSearchTile'),
          reason: 'elke resultaat moet een tegel met kamenaam krijgen');
      expect(body, contains('globalMessageSearch'),
          reason: 'de sectiekop moet gelokaliseerd zijn');
    });

    test('een globaal resultaat toont in WELKE kamer het stond', () {
      final body =
          File('lib/pages/chat_list/chat_list_body.dart').readAsStringSync();
      expect(body, contains('getLocalizedDisplayname'),
          reason: 'zonder kamernaam zie je alleen tekst, niet het gesprek');
      expect(body, contains('rooms'), );
      expect(body, contains("'event'"),
          reason: 'tik moet naar het bericht in de kamer springen');
    });
  });

  group('chat-zoekpagina zoekt live', () {
    test('de zoekterm heeft een debounce-listener', () {
      final page =
          File('lib/pages/chat_search/chat_search_page.dart').readAsStringSync();
      expect(page, contains('Timer(const Duration(milliseconds: 400)'),
          reason: 'live zoeken moet gedebouncet zijn, niet bij elke toetsaanslag');
      expect(page, contains('restartSearch()'),
          reason: 'na de debounce moet herstartSearch lopen');
      expect(page, contains("addListener(_onZoektermGewijzigd)"));
    });

    test('de timer wordt opgeruimd in dispose', () {
      final page =
          File('lib/pages/chat_search/chat_search_page.dart').readAsStringSync();
      final disposeStart = page.indexOf('void dispose()');
      final disposeEind =
          (disposeStart + 600).clamp(0, page.length).toInt();
      final dispose = page.substring(disposeStart, disposeEind);
      expect(dispose, contains('_zoekTimer?.cancel()'),
          reason: 'een lekkende timer firing na dispose crasht');
    });

    test('wis-knop in het zoekveld leegt de term', () {
      final view =
          File('lib/pages/chat_search/chat_search_view.dart').readAsStringSync();
      expect(view, contains('Icons.clear'));
      expect(view, contains('searchController.clear()'));
    });
  });

  group('globale zoekopdracht gebruikt de server-API', () {
    test('POST /client/v3/search met room_events', () {
      final bron =
          File('lib/utils/all_chats_search.dart').readAsStringSync();
      expect(bron, contains("'/client/v3/search'"));
      expect(bron, contains("'room_events'"));
      expect(bron, contains("'search_term': searchTerm"));
      expect(bron, contains("'order_by': 'recent'"));
    });

    test('chat_list valt terug op lokaal als de server faalt', () {
      final bron =
          File('lib/pages/chat_list/chat_list.dart').readAsStringSync();
      final start = bron.indexOf('Future<List<sdk.Event>> _searchAllMessages');
      final blok = bron.substring(start, start + 1400);
      expect(blok, contains('searchAllRoomMessages'),
          reason: 'serverzoek moet eerst geprobeerd worden');
      expect(blok, contains('val terug op lokaal'),
          reason: 'bij serverfout moet de lokale speurtocht als fallback dienen');
    });

    test('lokale resultaten worden op datum gesorteerd', () {
      final bron =
          File('lib/pages/chat_list/chat_list.dart').readAsStringSync();
      expect(bron, contains('originServerTs.compareTo'));
    });
  });

  group('gelokaliseerde datums in de filterchips', () {
    test('geen losse d/m/j-interpolatie in de zoekpagina', () {
      final view =
          File('lib/pages/chat_search/chat_search_view.dart').readAsStringSync();
      expect(view.contains("'\${d.day}/\${d.month}/\${d.year}'"), isFalse,
          reason: 'datumnotatie moet via de gelokaliseerde extensie');
      expect(view, contains('localizedDate(context)'));
    });

    test('localizedDate bestaat in de extensie', () {
      final ext =
          File('lib/utils/date_time_extension.dart').readAsStringSync();
      expect(ext, contains('String localizedDate(BuildContext context)'));
      expect(ext, contains('DateFormat.yMMMd'));
    });
  });
}
