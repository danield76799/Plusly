// SchildiChat-tweaks: app-badge, knoppen verbergen, bubbelvorm en
// openen-op-eerste-ongelezen. Bron-toetsen bewaken de bedrading tussen de
// instellingen, de UI en de plekken waar de waarde echt gelezen wordt.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _bron(String pad) => File(pad).readAsStringSync();

void main() {
  late String settings;
  late String chatView;
  late String inputRow;
  late String bubble;
  late String chat;
  late String chatList;
  late String badgeService;

  setUpAll(() {
    settings = _bron('lib/config/setting_keys.dart');
    chatView = _bron('lib/pages/chat/chat_view.dart');
    inputRow = _bron('lib/pages/chat/chat_input_row.dart');
    bubble = _bron('lib/pages/chat/events/message_bubble.dart');
    chat = _bron('lib/pages/chat/chat.dart');
    chatList = _bron('lib/pages/chat_list/chat_list.dart');
    badgeService = _bron('lib/utils/app_badge_service.dart');
  });

  group('instellingen bestaan', () {
    test('alle vijf instellingen staan in setting_keys', () {
      for (final key in [
        'showAppBadge',
        'showCallButton',
        'showVoiceMessageButton',
        'openAtFirstUnread',
        'bubbleCornerRadius',
        'showBubbleTail',
      ]) {
        expect(settings.contains('$key<'), isTrue, reason: '$key ontbreekt');
      }
    });

    test('de teksten staan in beide talen', () {
      for (final pad in [
        'assets/l10n/intl_nl.arb',
        'assets/l10n/intl_en.arb',
      ]) {
        final arb = jsonDecode(_bron(pad)) as Map<String, dynamic>;
        for (final key in [
          'showAppBadge',
          'showCallButton',
          'showVoiceMessageButton',
          'openAtFirstUnread',
          'bubbleCornerRadius',
          'showBubbleTail',
        ]) {
          expect(arb[key], isA<String>(), reason: '$key ontbreekt in $pad');
        }
      }
    });
  });

  group('knoppen verbergen', () {
    test('de belknop respecteert showCallButton', () {
      expect(chatView.contains('AppSettings.showCallButton.value'), isTrue);
      expect(
        chatView.contains('AppSettings.showCallButton.value &&\n            AppSettings.experimentalJitsi.value'),
        isTrue,
        reason: 'ook de Jitsi-knop moet verborgen worden',
      );
    });

    test('de spraakberichtknop respecteert showVoiceMessageButton', () {
      expect(inputRow.contains('AppSettings.showVoiceMessageButton.value'), isTrue);
      expect(
        inputRow.contains('showVoiceButton ||\n                      controller.sendController.text.isNotEmpty'),
        isTrue,
        reason: 'zonder tekst verdwijnt de knop; met tekst moet send verschijnen',
      );
    });

    test('de schakelaars staan in chatinstellingen', () {
      final view = _bron('lib/pages/settings_chat/settings_chat_view.dart');
      expect(view.contains('L10n.of(context).showCallButton'), isTrue);
      expect(view.contains('L10n.of(context).showVoiceMessageButton'), isTrue);
      expect(view.contains('AppSettings.showCallButton'), isTrue);
      expect(view.contains('AppSettings.showVoiceMessageButton'), isTrue);
    });
  });

  group('bubbelvorm', () {
    test('de bubbel gebruikt de instelbare hoekradius', () {
      expect(bubble.contains('AppSettings.bubbleCornerRadius.value'), isTrue);
      expect(bubble.contains('Radius.circular(bubbleRadius)'), isTrue);
    });

    test('het staartje is uitschakelbaar', () {
      expect(bubble.contains('AppSettings.showBubbleTail.value'), isTrue);
    });

    test('de stijl-instellingen tonen de slider en de schakelaar', () {
      final view = _bron('lib/pages/settings_style/settings_style_view.dart');
      expect(view.contains('L10n.of(context).bubbleCornerRadius'), isTrue);
      expect(view.contains('changeBubbleCornerRadius'), isTrue);
      expect(view.contains('AppSettings.showBubbleTail'), isTrue);
      final controller = _bron('lib/pages/settings_style/settings_style.dart');
      expect(controller.contains('AppSettings.bubbleCornerRadius.setItem'), isTrue);
    });
  });

  group('openen op eerste ongelezen bericht', () {
    test('de scrollpositie volgt de instelling', () {
      expect(chat.contains('AppSettings.openAtFirstUnread.value'), isTrue);
      expect(
        chat.contains('AutoScrollPosition.begin'),
        isTrue,
        reason: 'de ongelezen-marker moet bovenaan de tijdlijn komen',
      );
    });

    test('de schakelaar staat in chatinstellingen', () {
      final view = _bron('lib/pages/settings_chat/settings_chat_view.dart');
      expect(view.contains('AppSettings.openAtFirstUnread'), isTrue);
      expect(view.contains('L10n.of(context).openAtFirstUnread'), isTrue);
    });
  });

  group('app-icoonbadge', () {
    test('de service telt ongelezen kamers met dezelfde predicate als de lijst', () {
      expect(badgeService.contains('isEffectivelyUnreadSync'), isTrue);
      expect(badgeService.contains('!room.isSpace'), isTrue);
      expect(badgeService.contains('AppBadgePlus.updateBadge(count)'), isTrue);
      expect(badgeService.contains('AppBadgePlus.isSupported()'), isTrue);
    });

    test('de chatlijst start de badge-update en luistert naar sync', () {
      expect(
        chatList.contains('AppBadgeService.instance.updateFromClient'),
        isTrue,
      );
      expect(chatList.contains('badgeClient.onSync.stream.listen'), isTrue);
    });

    test('de schakelaar roept de service aan en de dependency staat in pubspec', () {
      final view = _bron('lib/pages/settings_chat/settings_chat_view.dart');
      expect(view.contains('AppBadgeService.instance.setEnabled'), isTrue);
      final pubspec = _bron('pubspec.yaml');
      expect(pubspec.contains('app_badge_plus:'), isTrue);
    });
  });
}
