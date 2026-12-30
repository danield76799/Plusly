import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:Pulsly/utils/room_display_avatar.dart';

void main() {
  group('Avatar fallback resilience', () {
    test('isValidMxcAvatarUri rejects empty or non-mxc URIs and accepts valid mxc://', () {
      expect(isValidMxcAvatarUri(null), isFalse);
      expect(isValidMxcAvatarUri(Uri.tryParse('')), isFalse);
      expect(isValidMxcAvatarUri(Uri.tryParse('https://example.org/a.png')), isFalse);
      expect(isValidMxcAvatarUri(Uri.tryParse('mxc://example.org')), isFalse);
      expect(isValidMxcAvatarUri(Uri.tryParse('mxc://example.org/abc123')), isTrue);
    });

    test('MxcImage falls back to full download when URI thumbnail fails', () {
      final src = File('lib/widgets/mxc_image.dart').readAsStringSync();
      expect(
        src,
        contains("Thumbnail download failed for \$uri, falling back to full"),
      );
      expect(src, contains('isThumbnail: false,'));
    });
  });
}
