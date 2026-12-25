// Regressietests voor de WhatsApp-berichtbubbels:
//
// 1. WhatsApp bovenhoek-staart op het eerste bericht van een blok + subtiele schaduw.
// 2. Tijdstip & vinkjes op elk bericht (bij foto's zonder bijschrift in de
//    donkere overlay-pil op de foto + 3px fotokader).
// 3. Gekleurde afzendernaam binnenin de bubbel bij groepschats.
// 4. Reply-blokken met afzenderkleur (4px balk + naam) en media-thumbnail.
// 5. WhatsApp 6-emoji reactiebalk op long-press bij standaard bubbels.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Pulsly/pages/chat/events/bubble_tail.dart';

String _code(String pad) {
  final c = File(pad).readAsStringSync();
  final zonderBlok = c.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  return zonderBlok
      .split('\n')
      .map((r) => r.replaceAll(RegExp(r'//.*$', multiLine: true), ''))
      .join('\n');
}

void main() {
  late String bubble;
  late String reply;
  late String imageBubble;
  late String overlay;

  setUpAll(() {
    bubble = _code('lib/pages/chat/events/message_bubble.dart');
    reply = _code('lib/pages/chat/events/reply_content.dart');
    imageBubble = _code('lib/pages/chat/events/image_bubble.dart');
    overlay = _code('lib/pages/chat/quick_reactions_overlay.dart');
  });

  group('WhatsApp bovenstaart en bubbelschaduw', () {
    testWidgets('BubbleTail tekent bovenhoek-variant voor eigen en inkomend', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                BubbleTail(color: Color(0xFFD9FDD3), ownMessage: true, top: true),
                BubbleTail(color: Colors.white, ownMessage: false, top: true),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BubbleTail), findsNWidgets(2));
    });

    test('MessageBubble plaatst de staart bovenaan het eerste bericht met schaduw', () {
      expect(bubble.contains('final showTail = !nextEventSameSender;'), isTrue);
      expect(
        bubble.contains('BubbleTail(color: bubbleColor, ownMessage: ownMessage, top: true)'),
        isTrue,
      );
      expect(bubble.contains('boxShadow: ['), isTrue);
    });
  });

  group('Tijdstip, fotokader en afzendernaam in bubbel', () {
    test('elk bericht toont tijdstip; foto zonder bijschrift krijgt kader + overlay-vinkjes', () {
      expect(bubble.contains('final showTimestamp = !isFramedImage;'), isTrue);
      expect(bubble.contains('EdgeInsets.all(3.0)'), isTrue);
      expect(bubble.contains('imageStatusOverlay: imageStatusOverlay'), isTrue);
      expect(imageBubble.contains('final Widget? statusOverlay;'), isTrue);
      expect(imageBubble.contains('child: statusOverlay ??'), isTrue);
    });

    test('afzendernaam bij groepen staat binnenin _buildBubble', () {
      expect(bubble.contains('if (senderHeaderName != null)'), isTrue);
      expect(bubble.contains('senderHeaderName:'), isTrue);
    });
  });

  group('Reply-blokken en snelle reacties', () {
    test('ReplyContent gebruikt afzenderkleur en toont media-thumbnail', () {
      expect(reply.contains('const Color(0xFF00A884)'), isTrue);
      expect(reply.contains('senderName.color'), isTrue);
      expect(reply.contains('if (hasMediaThumbnail)'), isTrue);
      expect(reply.contains('MxcImage('), isTrue);
    });

    test('QuickReactionsOverlay heeft de 6 WhatsApp-emojis en long-press opent het berichtmenu', () {
      for (final emoji in ['👍', '❤️', '😂', '😮', '😢', '🙏']) {
        expect(overlay.contains("'$emoji'"), isTrue, reason: '$emoji ontbreekt');
      }
      expect(bubble.contains('widget.onSelect(event, _tapPosition)'), isTrue);
    });
  });
}
