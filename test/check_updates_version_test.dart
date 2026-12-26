import 'package:Pulsly/utils/check_updates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isNewerVersion ABI/flavor offsets', () {
    test('arm64-v8a (offset 0) op laatste versie geeft geen valse update', () {
      expect(isNewerVersion('v1.4.17+27696', '1.4.17+27696'), isFalse);
      expect(isNewerVersion('v1.4.17+27697', '1.4.17+27696'), isTrue);
    });

    test('armeabi-v7a (offset 1000) op laatste versie geeft geen valse update', () {
      expect(isNewerVersion('v1.4.17+27696', '1.4.17+26696'), isFalse);
      expect(isNewerVersion('v1.4.17+27697', '1.4.17+26696'), isTrue);
    });

    test('Play Store AAB (offset 2000) op laatste versie geeft geen valse update', () {
      expect(isNewerVersion('v1.4.17+27696', '1.4.17+25696'), isFalse);
      expect(isNewerVersion('v1.4.17+27697', '1.4.17+25696'), isTrue);
    });
  });
}
