import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MainActivity uses FlutterFragmentActivity, preserves engine, and uses RenderMode.texture on rotation', () {
    final src = File(
      'android/app/src/main/kotlin/com/danield/plusly/app/MainActivity.kt',
    ).readAsStringSync();
    expect(src, contains('override fun getRenderMode(): RenderMode = RenderMode.texture'));
    expect(src, contains('class MainActivity : FlutterFragmentActivity()'));
    expect(src, contains('destroy_engine_with_fragment'));
    expect(src, contains('FlutterEngine(context.applicationContext'));
  });

  test('AndroidManifest lets Android recreate MainActivity on rotation while preserving cached engine', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains('android:name="io.flutter.embedding.android.EnableImpeller"'),
    );
    expect(manifest, contains('android:value="false"'));
    expect(manifest, isNot(contains('configChanges="orientation|')));
  });
}
