import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Message editing flow (FluffyChat parity)', () {
    test('ReplyDisplay wraps _EditContent Text in Expanded and hides mention toggle when editing', () {
      final src = File('lib/pages/chat/reply_display.dart').readAsStringSync();
      expect(src, contains('if (controller.replyEvent != null)'));
      expect(src, contains('Expanded(\n          child: Text('));
      expect(src, contains(".replaceAll('\\n', ' ')"));
    });

    test('editSelectedEventAction clears replyEvent, guards timeline, and syncs _inputTextIsEmpty', () {
      final src = File('lib/pages/chat/chat.dart').readAsStringSync();
      final start = src.indexOf('void editSelectedEventAction(');
      expect(start, isNot(-1));
      final body = src.substring(start, start + 1100);
      expect(body, contains('if (timeline == null) return;'));
      expect(body, contains('replyEvent = null;'));
      expect(body, contains('_inputTextIsEmpty = editedText.isEmpty;'));
      expect(body, contains('TextSelection.collapsed(offset: editedText.length)'));
    });

    test('send() restores pendingText after editing a message', () {
      final src = File('lib/pages/chat/chat.dart').readAsStringSync();
      final start = src.indexOf('final editEventId = editEvent?.eventId;');
      expect(start, isNot(-1));
      final body = src.substring(start, start + 450);
      expect(body, contains('final restorePendingText = editEvent != null ? pendingText : \'\';'));
      expect(body, contains('if (restorePendingText.isNotEmpty)'));
    });
  });
}
