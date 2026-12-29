import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MainActivity keeps default SurfaceView and uses applicationContext', () {
    final src = File(
      'android/app/src/main/kotlin/com/danield/plusly/app/MainActivity.kt',
    ).readAsStringSync();
    expect(src, isNot(contains('RenderMode.texture')));
    expect(src, contains('FlutterEngine(context.applicationContext'));
  });

  test('AndroidManifest disables Impeller to prevent Android 16/17 rotation distortion', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains('android:name="io.flutter.embedding.android.EnableImpeller"'),
    );
    expect(manifest, contains('android:value="false"'));
  });
}
