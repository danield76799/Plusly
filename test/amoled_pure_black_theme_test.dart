import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('FluffyThemes.buildTheme maakt AMOLED pureBlack echt pikzwart inclusief kop en scaffold', () {
    final source = _stripComments(
      File('lib/config/themes.dart').readAsStringSync(),
    );
    expect(source, contains("surfaceContainerLow: extraDarkColors['surfaceContainerLow']"));
    expect(source, contains("surfaceContainerLowest: extraDarkColors['surfaceContainerLowest']"));
    expect(source, contains("surfaceDim: extraDarkColors['surfaceDim']"));
    expect(source, contains('final isPureBlackDark = brightness == Brightness.dark && pureBlack == true;'));
    expect(source, contains('scaffoldBackgroundColor: isPureBlackDark ? Colors.black : null'));
  });
}
