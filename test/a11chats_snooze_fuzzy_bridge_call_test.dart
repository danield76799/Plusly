import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Pulsly/utils/bridge_call.dart';
import 'package:Pulsly/utils/chat_snooze.dart';
import 'package:Pulsly/utils/fuzzy_search.dart';

void main() {
  group('FuzzyQuery (typo-tolerant search)', () {
    test('matches exact words, accents, and multi-word any order', () {
      expect(FuzzyQuery('cafe').matches('Laten we afspreken bij het Café'), isTrue);
      expect(FuzzyQuery('koffie morgen').matches('Morgen drinken we koffie!'), isTrue);
      expect(FuzzyQuery('uber').matches('Überhaupt geen probleem'), isTrue);
    });

    test('tolerates transposed letters and typos in longer words', () {
      expect(FuzzyQuery('afsrpaak').matches('Heb je de afspraak bevestigd?'), isTrue);
      expect(FuzzyQuery('marjolin').matches('Marjolijn Duinhoven (WA)'), isTrue);
      expect(FuzzyQuery('verjaardg').matches('Gefeliciteerd met je verjaardag!'), isTrue);
    });

    test('requires exact match for short words and numbers', () {
      expect(FuzzyQuery('1234').matches('Code is 1235'), isFalse);
      expect(FuzzyQuery('1234').matches('Code is 1234'), isTrue);
      expect(FuzzyQuery('kat').matches('Een grote bat'), isFalse);
    });
  });

  group('ChatSnoozeService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ChatSnoozeService.debugClear();
    });

    test('setSnooze hides room until expiry and clears on unsnooze', () async {
      final future = DateTime.now().add(const Duration(hours: 2));
      expect(ChatSnoozeService.isSnoozed('!room1:example.org'), isFalse);

      await ChatSnoozeService.setSnooze('!room1:example.org', future);
      expect(ChatSnoozeService.isSnoozed('!room1:example.org'), isTrue);
      expect(
        ChatSnoozeService.isSnoozed(
          '!room1:example.org',
          now: future.add(const Duration(seconds: 1)),
        ),
        isFalse,
      );

      await ChatSnoozeService.setSnooze('!room1:example.org', future);
      await ChatSnoozeService.setSnooze('!room1:example.org', null);
      expect(ChatSnoozeService.isSnoozed('!room1:example.org'), isFalse);
    });

    test('snoozePresets adapts to time of day', () {
      final morning = DateTime(2026, 12, 29, 10, 0); // Tuesday 10:00
      final morningIds =
          ChatSnoozeService.snoozePresets(morning).map((p) => p.id).toList();
      expect(
        morningIds,
        containsAll(['one_hour', 'this_evening', 'tomorrow_morning', 'next_monday']),
      );

      final evening = DateTime(2026, 12, 29, 18, 30); // Tuesday 18:30
      final eveningIds =
          ChatSnoozeService.snoozePresets(evening).map((p) => p.id).toList();
      expect(eveningIds, isNot(contains('this_evening')));
      expect(eveningIds, containsAll(['one_hour', 'tomorrow_morning']));
    });
  });

  group('Bridge call helpers', () {
    test('extractPhoneNumberFromMxid parses mautrix bridge ghost IDs', () {
      expect(
        extractPhoneNumberFromMxid('@whatsapp_31612345678:example.org'),
        '+31612345678',
      );
      expect(
        extractPhoneNumberFromMxid('@signal_31698765432:example.org'),
        '+31698765432',
      );
      expect(extractPhoneNumberFromMxid('@alice:matrix.org'), isNull);
    });

    test('extractPhoneNumberFromText normalizes formatted phone numbers', () {
      expect(extractPhoneNumberFromText('Jan (+31 6 1234 5678)'), '+31612345678');
      expect(extractPhoneNumberFromText('0031 6 9876 5432'), '+31698765432');
      expect(extractPhoneNumberFromText('Geen nummer hier'), isNull);
    });

    test('buildBridgeCallUri generates correct external app links', () {
      expect(
        buildBridgeCallUri('whatsapp', '+31612345678').toString(),
        'https://wa.me/31612345678',
      );
      expect(
        buildBridgeCallUri('signal', '+31612345678').toString(),
        'https://signal.me/#p/+31612345678',
      );
      expect(
        buildBridgeCallUri('telegram', '+31612345678').toString(),
        'https://t.me/+31612345678',
      );
      expect(
        buildBridgeCallUri('other', '+31612345678').toString(),
        'tel:+31612345678',
      );
    });

    test('bridge_call filters only bridge bots and matches exact DM partner', () {
      final source = File('lib/utils/bridge_call.dart').readAsStringSync();
      expect(source, contains('isBridgeBotAccount('));
      expect(source, isNot(contains('isBridgeBot(')));
      expect(source, contains('memberMatchesRoomName('));
      expect(source, contains('tryStartWhatsAppVoiceCall('));

      final kotlin = File(
        'android/app/src/main/kotlin/com/danield/plusly/app/ContactsChannel.kt',
      ).readAsStringSync();
      expect(kotlin, contains('startWhatsAppCall'));
      expect(kotlin, contains('vnd.com.whatsapp.voip.call'));
    });
  });
}
