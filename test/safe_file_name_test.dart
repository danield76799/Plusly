import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Pulsly/utils/safe_file_name.dart';

void main() {
  test('sanitizeFileName houdt alleen de basename over', () {
    expect(sanitizeFileName('../../evil.apk'), 'evil.apk');
    expect(sanitizeFileName(r'..\\..\\evil.apk'), 'evil.apk');
    expect(sanitizeFileName('/tmp/../evil.apk'), 'evil.apk');
    expect(sanitizeFileName('..'), 'download');
    expect(sanitizeFileName(''), 'download');
  });

  test('sanitizeFileName verwijdert onveilige tekens', () {
    expect(sanitizeFileName('a:b*c?.mp4'), 'a_b_c_.mp4');
    expect(sanitizeFileName('.hidden'), 'hidden');
  });

  test('safeFileInDirectory blijft binnen de doelmap', () {
    final directory = Directory.systemTemp.createTempSync('plusly-safe-');
    addTearDown(() => directory.deleteSync(recursive: true));

    final file = safeFileInDirectory(directory, '../../evil.apk');
    expect(file.path, endsWith('/evil.apk'));
    expect(file.parent.path, directory.path);
  });
}
