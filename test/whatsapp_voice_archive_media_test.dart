import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('RecordingInputRow gebruikt WhatsApp-groene verzendknop en veeg-om-te-annuleren', () {
    final source = _stripComments(
      File('lib/pages/chat/recording_input_row.dart').readAsStringSync(),
    );
    expect(source, contains('WhatsAppSendIcon'));
    expect(source, contains('theme.sendButtonColor'));
    expect(source, contains('onHorizontalDragEnd'));
    expect(source, contains('Icons.fiber_manual_record'));
  });

  test('AudioPlayerWidget toont afzender-avatar met microfoonbadge en snelheidspil', () {
    final source = _stripComments(
      File('lib/pages/chat/events/audio_player.dart').readAsStringSync(),
    );
    expect(source, contains('Avatar('));
    expect(source, contains('Icons.mic'));
    expect(source, contains('BorderRadius.circular(14)'));
  });

  test('ChatListContextActions biedt Archiveren / Uit archief halen zonder kamer te verlaten', () {
    final source = _stripComments(
      File('lib/pages/chat_list/chat_list_context_actions.dart').readAsStringSync(),
    );
    expect(source, contains('Icons.archive_outlined'));
    expect(source, contains('Icons.unarchive_outlined'));
    expect(source, contains("'Archiveren'"));
    expect(source, contains("'Uit archief halen'"));
    expect(source, contains('room.setLowPriority(archive)'));
  });

  test('SendFileDialog heeft fullscreen media-preview met bijschriftbalk en verzendknop', () {
    final source = _stripComments(
      File('lib/pages/chat/send_file_dialog.dart').readAsStringSync(),
    );
    expect(source, contains('_openFullscreenPreview'));
    expect(source, contains('InteractiveViewer('));
    expect(source, contains('Icons.fullscreen'));
  });
}
