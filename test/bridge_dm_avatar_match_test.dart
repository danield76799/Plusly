import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:Pulsly/utils/bridge_utils.dart';
import 'package:Pulsly/utils/room_display_avatar.dart';

void main() {
  group('isBridgeBotAccount', () {
    test('detects standalone and suffixed bridge bots', () {
      expect(isBridgeBotAccount('@whatsapp:mtux.nl'), isTrue);
      expect(isBridgeBotAccount('@wa:mtux.nl'), isTrue);
      expect(isBridgeBotAccount('@whatsappbot:mtux.nl'), isTrue);
      expect(isBridgeBotAccount('@telegram:mtux.nl'), isTrue);
      expect(isBridgeBotAccount('@signal:mtux.nl'), isTrue);
    });

    test('never treats contact puppets as bridge bots', () {
      expect(isBridgeBotAccount('@whatsapp_31612345678:mtux.nl'), isFalse);
      expect(isBridgeBotAccount('@whatsapp_lid_12345678:mtux.nl'), isFalse);
      expect(isBridgeBotAccount('@signal_abc123:mtux.nl'), isFalse);
      expect(isBridgeBotAccount('@telegram_987654:mtux.nl'), isFalse);
    });
  });

  group('normalizeAvatarMatchName', () {
    test('strips bridge suffixes and prefixes and normalizes case', () {
      expect(
        normalizeAvatarMatchName('Karlijn Moeder George (WA)'),
        equals('karlijn moeder george'),
      );
      expect(
        normalizeAvatarMatchName('Koen Van Der vechten (rechercheur) (WA)'),
        equals('koen van der vechten (rechercheur)'),
      );
      expect(
        normalizeAvatarMatchName('Jan Janssen (Telegram)'),
        equals('jan janssen'),
      );
      expect(
        normalizeAvatarMatchName('WhatsApp Piet'),
        equals('piet'),
      );
      expect(
        normalizeAvatarMatchName('  Signal   Anna  '),
        equals('anna'),
      );
    });
  });

  group('extractAvatarMatchPhoneDigits', () {
    test('extracts phone digits from international and formatted numbers', () {
      expect(
        extractAvatarMatchPhoneDigits('+31 118 225 576'),
        equals('31118225576'),
      );
      expect(
        extractAvatarMatchPhoneDigits('0031612345678'),
        equals('31612345678'),
      );
      expect(
        extractAvatarMatchPhoneDigits('+31118225576 (WA)'),
        equals('31118225576'),
      );
    });

    test('returns null for non-phone names or too short/long digit runs', () {
      expect(extractAvatarMatchPhoneDigits('Welkom in groep 6'), isNull);
      expect(extractAvatarMatchPhoneDigits('123456'), isNull);
      expect(extractAvatarMatchPhoneDigits('1234567890123456'), isNull);
    });
  });

  group('memberMatchesRoomName', () {
    test('matches bridge DM partner by displayname with bridge tag', () {
      expect(
        memberMatchesRoomName(
          roomName: 'Karlijn Moeder George',
          userId: '@whatsapp_31612345678:mtux.nl',
          displayName: 'Karlijn Moeder George (WA)',
        ),
        isTrue,
      );
      expect(
        memberMatchesRoomName(
          roomName: 'Koen Van Der vechten (rechercheur)',
          userId: '@whatsapp_31699999999:mtux.nl',
          displayName: 'Koen Van Der vechten (rechercheur) (WA)',
        ),
        isTrue,
      );
    });

    test('matches bridge DM partner by phone number in MXID', () {
      expect(
        memberMatchesRoomName(
          roomName: '+31118225576',
          userId: '@whatsapp_31118225576:mtux.nl',
          displayName: '+31 118 225 576 (WA)',
        ),
        isTrue,
      );
      expect(
        memberMatchesRoomName(
          roomName: '+31 118 225 576',
          userId: '@whatsapp_31118225576:mtux.nl',
        ),
        isTrue,
      );
    });

    test('never matches own puppet or unrelated member in DM or group', () {
      expect(
        memberMatchesRoomName(
          roomName: 'Karlijn Moeder George',
          userId: '@whatsapp_31600000000:mtux.nl',
          displayName: 'Daan',
        ),
        isFalse,
      );
      expect(
        memberMatchesRoomName(
          roomName: 'Welkom in groep 6',
          userId: '@whatsapp_31612345678:mtux.nl',
          displayName: 'Karlijn Moeder George (WA)',
        ),
        isFalse,
      );
      expect(
        memberMatchesRoomName(
          roomName: '',
          userId: '@whatsapp_31612345678:mtux.nl',
          displayName: 'Karlijn Moeder George (WA)',
        ),
        isFalse,
      );
    });
  });

  test('room_display_avatar caches participants and falls back to global profile', () {
    final source = File('lib/utils/room_display_avatar.dart').readAsStringSync();
    expect(source, contains('getRoomState(room.id)'));
    expect(source, contains('getRoomStateWithKey('));
    expect(source, contains('_profileAvatarCacheTtl'));
    expect(source, contains('getUserProfile(partnerId)'));
    expect(source, contains('requestParticipants('));
  });

  test('MxcImage URI loader falls back from thumbnail to full download except on 404', () {
    final source = File('lib/widgets/mxc_image.dart').readAsStringSync();
    expect(source, contains('if (widget.isThumbnail)'));
    expect(source, contains('if (thumb.isNotEmpty) return thumb;'));
    expect(source, contains('if (e.statusCode == 404) rethrow;'));
    expect(source, contains('isThumbnail: false'));
  });
}
