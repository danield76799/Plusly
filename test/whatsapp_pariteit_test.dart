import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regressietests voor de drie WhatsApp-pariteit-graantjes uit SchildiChat:
/// 1. emoji-only berichten ALTIJD groot (ook bij meer dan 3 emoji's)
/// 2. composer: emoji-knop LINKS, attachment-knop RECHTS
/// 3. vrije tekst-reacties + afbeelding-reacties (MSC3746) blijven werken

void main() {
  group('emoji-only berichten worden groot', () {
    test('geen bovengrens meer op het aantal emoji', () {
      final bron =
          File('lib/pages/chat/events/message_content.dart').readAsStringSync();
      final start = bron.indexOf('final bigEmotes');
      final blok = bron.substring(start, start + 700);
      expect(blok, contains('event.onlyEmotes && event.numberEmotes > 0'));
      expect(blok, isNot(contains('<= 3')),
          reason: 'de limiet van 3 emoji liet "🎉🎉🎉🎉" klein — WhatsApp '
              'toont élke emoji-only bericht groot');
      expect(blok, contains('fontSize * 5'));
    });

    test('de SDK telt emoji-only correct (onlyEmotes/numberEmotes)', () {
      final sdk =
          File('third_party/matrix-dart-sdk/lib/src/event.dart')
              .readAsStringSync();
      expect(sdk, contains('bool get onlyEmotes'));
      expect(sdk, contains('int get numberEmotes'));
    });
  });

  group('composer: emoji links, attachment rechts', () {
    test('prefixIcon is de emoji-knop (links)', () {
      final bron =
          File('lib/pages/chat/chat_input_row.dart').readAsStringSync();
      final prefix = bron.indexOf('prefixIcon:');
      final suffix = bron.indexOf('suffixIcon:');
      expect(prefix, greaterThan(0));
      expect(suffix, greaterThan(prefix));
      final prefixBlok = bron.substring(prefix, suffix);
      expect(prefixBlok, contains('emoji_emotions'),
          reason: 'emoji moet links (prefix) staan, zoals WhatsApp');
      expect(prefixBlok, isNot(contains('attach_file')),
          reason: 'de paperclip mag niet meer links staan');
    });

    test('suffixIcon bevat attachment én camera (rechts)', () {
      final bron =
          File('lib/pages/chat/chat_input_row.dart').readAsStringSync();
      final suffix = bron.indexOf('suffixIcon:');
      final blok = bron.substring(suffix, suffix + 1600);
      expect(blok, contains('attach_file'));
      expect(blok, contains('camera_alt_outlined'));
    });

    test('de attachment-grid zit nog steeds achter de knop', () {
      final bron =
          File('lib/pages/chat/chat_input_row.dart').readAsStringSync();
      expect(bron, contains('_showAttachmentGrid(context, controller)'));
    });
  });

  group('reacties: vrije tekst + afbeeldingen (MSC3746)', () {
    test(' reactions-picker heeft long-press voor vrije tekst-reactie', () {
      final bron =
          File('lib/pages/chat/reactions_picker.dart').readAsStringSync();
      expect(bron, contains('onLongPress'));
      expect(bron, contains('showTextInputDialog'));
      expect(bron, contains('sendEmojiAction(tekst.trim())'),
          reason: 'een vrije tekst moet als reactietoets worden verstuurd');
    });

    test('sendReaction goes via m.relates_to rel_type reaction', () {
      final sdk =
          File('third_party/matrix-dart-sdk/lib/src/room.dart')
              .readAsStringSync();
      final start = sdk.indexOf('sendReaction(String eventId');
      final blok = sdk.substring(start, start + 400);
      expect(blok, contains("'rel_type': RelationshipTypes.reaction"));
      expect(blok, contains("'key': key"));
    });

    test('afbeeldings-reacties (mxc://) renderen als afbeelding', () {
      final bron =
          File('lib/pages/chat/events/message_reactions.dart')
              .readAsStringSync();
      expect(bron, contains("startsWith('mxc://')"),
          reason: 'MSC3746: een reactietoets die een mxc-URI is moet als '
              'afbeelding getoond worden, niet als tekst');
      expect(bron, contains('MxcImage'));
    });

    test('lange tekst-reacties worden afgekapt in de weergave', () {
      final bron =
          File('lib/pages/chat/events/message_reactions.dart')
              .readAsStringSync();
      expect(bron, contains('renderKey.length > 10'),
          reason: 'een vrije tekst-reactie mag de bubbel niet opblazen');
    });
  });
}
