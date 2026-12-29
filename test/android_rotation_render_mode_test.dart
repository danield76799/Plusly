import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MainActivity uses FlutterFragmentActivity, preserves engine, and refreshes SurfaceView on rotation', () {
    final src = File(
      'android/app/src/main/kotlin/com/danield/plusly/app/MainActivity.kt',
    ).readAsStringSync();
    expect(src, isNot(contains('RenderMode.texture')));
    expect(src, contains('class MainActivity : FlutterFragmentActivity()'));
    expect(src, contains('destroy_engine_with_fragment'));
    expect(src, contains('override fun onConfigurationChanged'));
    expect(src, contains('view.holder.setSizeFromLayout()'));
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
