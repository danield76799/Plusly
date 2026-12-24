// Regressietests voor WhatsApp-chatlijst (filterpillen + Gearchiveerd-balk)
// en media-details (2x2 galerij met +N-overlay + WhatsApp-groene verzendknop).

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
  test('chatlijst gebruikt ronde WhatsApp filter-pillen', () {
    final header = _code('lib/pages/chat_list/chat_list_header.dart');
    final tabIdx = header.indexOf('Widget _buildTabBar');
    final tabBlok = header.substring(tabIdx);
    expect(tabBlok.contains('BorderRadius.circular(99)'), isTrue);
    expect(tabBlok.contains('headerForeground.withValues(alpha: 0.14)'), isTrue);
  });

  test('chatlijst toont de compacte Gearchiveerd-balk richting /rooms/archive', () {
    final body = _code('lib/pages/chat_list/chat_list_body.dart');
    expect(body.contains("context.go('/rooms/archive')"), isTrue);
    expect(body.contains('Icons.archive_outlined'), isTrue);
    expect(body.contains('L10n.of(context).archive'), isTrue);
  });

  test('galerij beperkt het 2x2-raster tot 4 tegels met +N-overlay', () {
    final gallery = _code('lib/pages/chat/events/gallery_content.dart');
    expect(gallery.contains('const maxVisibleTiles = 4;'), isTrue);
    expect(gallery.contains("'+\$overflowCount'"), isTrue);
  });

  test('SendFileDialog gebruikt de WhatsApp-groene verzendknop met WhatsAppSendIcon', () {
    final sendDialog = _code('lib/pages/chat/send_file_dialog.dart');
    expect(sendDialog.contains('backgroundColor: theme.sendButtonColor'), isTrue);
    expect(sendDialog.contains('WhatsAppSendIcon('), isTrue);
  });
}
