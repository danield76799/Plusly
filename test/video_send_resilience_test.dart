import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('resizeVideo gebruikt LightCompressor met timeout en video/mp4 MIME-fallback', () {
    final source = _stripComments(
      File('lib/utils/resize_video.dart').readAsStringSync(),
    );
    expect(source, contains('LightCompressor()'));
    expect(source, contains('.timeout(const Duration(seconds: 60))'));
    expect(source, contains('LightCompressor().cancelCompression()'));
    expect(source, contains("'video/mp4'"));
    expect(source, contains('Unable to read compressed video'));
    expect(source, contains('.timeout(const Duration(seconds: 10))'));
  });

  test('kleine galerijvideo wordt niet onnodig gecomprimeerd', () {
    final source = _stripComments(
      File('lib/pages/chat/send_file_dialog.dart').readAsStringSync(),
    );
    expect(source, contains('videoNeedsCompression'));
    expect(source, contains('!videoNeedsCompression'));
    expect(source, contains('if (heeftVideo) compress = false;'));
  });

  test('SendFileDialog toont verzendfouten ook nadat het dialoog is gesloten', () {
    final source = _stripComments(
      File('lib/pages/chat/send_file_dialog.dart').readAsStringSync(),
    );
    expect(source, contains('final errorBg = Theme.of(context).colorScheme.errorContainer;'));
    expect(source, contains('backgroundColor: errorBg'));
    expect(source, isNot(contains('if (!mounted) return;\n        final label')));
  });
}
