// Regressietests voor de WhatsApp-chatlijst:
//
// 1. Rij-indeling: bovenste regel = naam + tijdstip; onderste regel =
//    WhatsAppTicks (blauw bij gelezen) + berichtpreview + mute/pin/groene badge.
// 2. Vlakke rijen zonder kaartmarge en met subtiele ingesprongen Divider.
// 3. Tik op avatar opent de snelle WhatsApp-profielpopup met chat- en infoknop.
// 4. Witte "Plusly"-titel op de groene header en WhatsApp chat-icoon op de FAB.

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
  late String item;
  late String header;
  late String view;

  setUpAll(() {
    item = _code('lib/pages/chat_list/chat_list_item.dart');
    header = _code('lib/pages/chat_list/chat_list_header.dart');
    view = _code('lib/pages/chat_list/chat_list_view.dart');
  });

  group('WhatsApp chatlijst-rij', () {
    test('bovenste regel toont naam en tijd; onderste regel toont pin, mute en badge', () {
      final titleIdx = item.indexOf('title: Row(');
      final subtitleIdx = item.indexOf('subtitle: Padding(');
      expect(titleIdx, greaterThan(0));
      expect(subtitleIdx, greaterThan(titleIdx));

      final titleBlok = item.substring(titleIdx, subtitleIdx);
      final subtitleBlok = item.substring(subtitleIdx);

      expect(titleBlok.contains('UnreadBubble('), isFalse);
      expect(titleBlok.contains('Icons.push_pin'), isFalse);
      expect(titleBlok.contains('Icons.notifications_off_outlined'), isFalse);

      expect(subtitleBlok.contains('UnreadBubble('), isTrue);
      expect(subtitleBlok.contains('Icons.push_pin_outlined'), isTrue);
      expect(subtitleBlok.contains('Icons.notifications_off_outlined'), isTrue);
    });

    test('gebruikt WhatsAppTicks met readReceiptBlue voor eigen berichten', () {
      expect(item.contains('WhatsAppTicks('), isTrue);
      expect(item.contains('theme.readReceiptBlue'), isTrue);
    });

    test('gebruikt vlakke rijen met ingesprongen scheidingslijn', () {
      expect(item.contains('Divider('), isTrue);
      expect(item.contains('indent: compactMode ? 54 : 76'), isTrue);
    });

    test('tik op avatar opent de snelle profiel-popup', () {
      expect(item.contains('_showAvatarPreviewDialog('), isTrue);
      expect(item.contains('Icons.chat_outlined'), isTrue);
      expect(item.contains('Icons.info_outline'), isTrue);
    });
  });

  group('WhatsApp chatlijst-header en FAB', () {
    test('Plusly-titel in de header is wit voor contrast op groen', () {
      final titleIdx = header.indexOf("'Plusly'");
      expect(titleIdx, greaterThan(0));
      final blok = header.substring(titleIdx, titleIdx + 250);
      expect(blok.contains('color: Colors.white'), isTrue);
    });

    test('nieuw-chat FAB gebruikt het WhatsApp chat-icoon', () {
      expect(view.contains('Icons.chat'), isTrue);
      expect(view.contains('Icons.edit_outlined'), isFalse);
    });
  });
}
