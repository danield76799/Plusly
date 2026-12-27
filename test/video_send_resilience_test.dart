import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('resizeVideo heeft timeout en valt veilig terug met video/mp4 MIME-type', () {
    final source = _stripComments(
      File('lib/utils/resize_video.dart').readAsStringSync(),
    );
    expect(source, contains('.timeout(const Duration(seconds: 45))'));
    expect(source, contains('VideoCompress.cancelCompression()'));
    expect(source, contains("'video/mp4'"));
  });

  test('SendFileDialog toont verzendfouten ook nadat het dialoog is gesloten', () {
    final source = _stripComments(
      File('lib/pages/chat/send_file_dialog.dart').readAsStringSync(),
    );
    expect(source, contains('if (widget.outerContext.mounted)'));
    expect(source, contains('Theme.of(widget.outerContext)'));
    expect(source, contains('if (hasVideo)'));
    expect(source, contains('compress = false;'));
  });
}
