// Regressietests voor de strakkere chat-weergave (WhatsApp-stijl).
//
// 1. De chat-AppBar toont geen dubbele klok, geen los slotje en geen dubbele
//    zoekknop meer; versleuteling zit netjes in het 3-puntjesmenu.
// 2. Directe VoIP-chats tonen aparte knoppen voor videobellen en spraakbellen,
//    met het menu altijd helemaal rechts.
// 3. De scroll-naar-beneden knop gebruikt de WhatsApp dubbele chevron met
//    groene badge.
// 4. De normale invoerbalk zweeft los op het chatbehang zonder extra grijze
//    buitenbox, en het bijlagen-grid gebruikt herkenbare gekleurde cirkels.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String pad) {
  final c = File(pad).readAsStringSync();
  final zonderBlok = c.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  return zonderBlok
      .split('\n')
      .map((r) => r.replaceAll(RegExp(r'//.*$', multiLine: true), ''))
      .join('\n');
}

void main() {
  late String chatView;
  late String chatMenu;
  late String chatTitle;
  late String inputRow;

  setUpAll(() {
    chatView = _code('lib/pages/chat/chat_view.dart');
    chatMenu = _code('lib/widgets/chat_settings_popup_menu.dart');
    chatTitle = _code('lib/pages/chat/chat_app_bar_title.dart');
    inputRow = _code('lib/pages/chat/chat_input_row.dart');
  });

  group('strakkere chat-AppBar', () {
    test('geen dubbele klok, los slotje of los zoekicoon in _appBarActions', () {
      expect(
        chatView.contains('EncryptionButton('),
        isFalse,
        reason: 'versleuteling hoort in het 3-puntjesmenu, niet los in de balk',
      );
      expect(
        chatView.contains('Stream.periodic(const Duration(minutes: 1))'),
        isFalse,
        reason: 'de dubbele klok in _appBarActions is overbodig naast ClockText',
      );
      final actionsStart = chatView.indexOf('List<Widget> _appBarActions');
      final actionsEnd = chatView.indexOf('Widget _buildInviteView');
      final actionsBlok = chatView.substring(actionsStart, actionsEnd);
      expect(
        actionsBlok.contains('Icons.search_outlined'),
        isFalse,
        reason: 'zoeken zit al in ChatSettingsPopupMenu',
      );
    });

    test('directe VoIP-chats hebben video- en spraakbelknoppen voor het menu', () {
      final actionsStart = chatView.indexOf('List<Widget> _appBarActions');
      final actionsEnd = chatView.indexOf('Widget _buildInviteView');
      final actionsBlok = chatView.substring(actionsStart, actionsEnd);

      final videoIdx = actionsBlok.indexOf('Icons.videocam_outlined');
      final voiceIdx = actionsBlok.indexOf('Icons.call_outlined');
      final menuIdx = actionsBlok.indexOf('ChatSettingsPopupMenu(');

      expect(videoIdx, greaterThan(0));
      expect(voiceIdx, greaterThan(videoIdx));
      expect(menuIdx, greaterThan(voiceIdx),
          reason: 'het 3-puntjesmenu staat altijd helemaal rechts');
    });

    test('versleuteling blijft bereikbaar via het chatmenu', () {
      expect(chatMenu.contains('ChatPopupMenuActions.encryption'), isTrue);
      expect(
        chatMenu.contains("context.go('/rooms/\${widget.room.id}/encryption')"),
        isTrue,
      );
    });

    test('selectiemodus gebruikt witte tekst/iconen op de gekleurde balk', () {
      expect(chatTitle.contains('theme.colorScheme.tertiary'), isFalse);
      expect(chatTitle.contains('Theme.of(context).colorScheme.tertiary'), isFalse);
      expect(chatView.contains('color: theme.colorScheme.tertiary'), isFalse);
    });
  });

  group('strakkere chat-onderkant', () {
    test('scroll-knop gebruikt dubbele pijl en groene WhatsApp-badge', () {
      expect(chatView.contains('Icons.keyboard_double_arrow_down'), isTrue);
      expect(chatView.contains('color: theme.whatsAppBadgeColor'), isTrue);
    });

    test('normale invoerpil zweeft zonder dubbele buitenbox', () {
      expect(chatView.contains('final needsSurfaceCard ='), isTrue);
      expect(chatView.contains('if (!needsSurfaceCard)'), isTrue);
    });

    test('bijlagen-grid heeft aparte WhatsApp-kleuren met witte iconen', () {
      expect(inputRow.contains('Color circleColor'), isTrue);
      expect(inputRow.contains('color: Colors.white, size: 26'), isTrue);
    });
  });
}
