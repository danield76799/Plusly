import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MainActivity uses RenderMode.texture to prevent rotation squash bug', () {
    final src = File(
      'android/app/src/main/kotlin/com/danield/plusly/app/MainActivity.kt',
    ).readAsStringSync();
    expect(src, contains('import io.flutter.embedding.android.RenderMode'));
    expect(
      src,
      contains('override fun getRenderMode(): RenderMode = RenderMode.texture'),
    );
  });
}
