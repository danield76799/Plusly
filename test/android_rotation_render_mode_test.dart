import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MainActivity uses FlutterFragmentActivity with default SurfaceView and cached engine', () {
    final src = File(
      'android/app/src/main/kotlin/com/danield/plusly/app/MainActivity.kt',
    ).readAsStringSync();
    expect(src, isNot(contains('RenderMode.texture')));
    expect(src, contains('class MainActivity : FlutterFragmentActivity()'));
    expect(src, contains('destroy_engine_with_fragment'));
    expect(src, contains('FlutterEngine(context.applicationContext'));
  });

  test('AndroidManifest locks MainActivity to portrait with standard configChanges', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:screenOrientation="portrait"'));
    expect(
      manifest,
      contains('android:configChanges="orientation|keyboardHidden|keyboard|screenSize|'),
    );
    expect(
      manifest,
      contains('android:name="io.flutter.embedding.android.EnableImpeller"'),
    );
    expect(manifest, contains('android:value="false"'));
  });
}
