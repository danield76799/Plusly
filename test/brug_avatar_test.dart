// Regressietests: brug-chats (WhatsApp, Telegram) moeten hun avatar tonen.
//
// Bruggen zetten de profielfoto op de *gebruiker* (de puppet van het andere
// netwerk), niet op de kamer. De chatlijst gebruikte alleen `room.avatar` en
// viel dan terug op de letter-avatar. De SDK-fallback dekt dat alleen voor als
// direct-chat gemarkeerde kamers; brugkamers zijn dat meestal niet.
//
// Nu bepaalt roomDisplayAvatar de avatar-bron: kamer-avatar, daarna de
// chatpartner c.q. eerste deelnemer met een avatar.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chatlijst gebruikt de avatar-resolver, niet alleen room.avatar', () {
    final bron = File(
      'lib/pages/chat_list/chat_list_item.dart',
    ).readAsStringSync();

    expect(
      bron,
      contains('roomDisplayAvatar(room)'),
      reason:
          'De chatlijst-rij moet roomDisplayAvatar gebruiken zodat brug-chats '
          'de avatar van hun chatpartner tonen in plaats van een letter',
    );
    expect(
      bron.contains('mxContent: room.avatar,'),
      isFalse,
      reason:
          'Alleen `room.avatar` gebruiken laat brug-chats zonder kamer-avatar '
          'terugvallen op een letter',
    );
  });

  test('hero-users laden wanneer de naam én de avatar ontbreken', () {
    final bron = File(
      'lib/pages/chat_list/chat_list_item.dart',
    ).readAsStringSync();

    expect(
      bron,
      contains('roomDisplayAvatar(room) == null'),
      reason:
          'Zonder expliciete kamer-avatar moeten de deelnemers worden geladen '
          '(hun m.room.member-avatar is de bron van de brug-profielfoto)',
    );
  });

  test('de opstartcache bewaart dezelfde avatar als de chatlijst', () {
    final bron = File(
      'lib/services/chat_list_cache_service.dart',
    ).readAsStringSync();

    expect(
      bron,
      contains('roomDisplayAvatar(r)'),
      reason:
          'Anders toont de gecachte lijst een letter en de echte lijst een '
          'foto — of andersom',
    );
  });

  test('de resolver valt terug op deelnemers, niet op de eigen gebruiker', () {
    final bron = File(
      'lib/utils/room_display_avatar.dart',
    ).readAsStringSync();

    expect(bron, contains('room.avatar'), reason: 'kamer-avatar gaat voor');
    expect(
      bron,
      contains('mHeroes'),
      reason: 'deelnemers (heroes) zijn de fallback voor brug-avatars',
    );
    expect(
      bron,
      contains('client.userID'),
      reason:
          'de eigen gebruiker mag niet de avatar van een ander gesprek leveren',
    );
  });
}
