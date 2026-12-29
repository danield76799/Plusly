import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('In-chat media gallery from ChatDetails', () {
    test('ChatDetailsView links to /rooms/{id}/search?tab=1 with localized labels', () {
      final src = File('lib/pages/chat_details/chat_details_view.dart')
          .readAsStringSync();
      expect(src, contains('L10n.of(context).sharedMedia'));
      expect(src, contains('L10n.of(context).sharedMediaDescription'));
      expect(src, contains('/rooms/\${room.id}/search?tab=1'));
    });

    test('ChatSearchPage supports initialTab and auto-loads non-zero tab', () {
      final src =
          File('lib/pages/chat_search/chat_search_page.dart').readAsStringSync();
      expect(src, contains('this.initialTab = 0'));
      expect(src, contains('final initialIndex = widget.initialTab.clamp(0, 3);'));
      expect(src, contains('if (initialIndex > 0)'));
    });

    test('routes.dart passes tab query parameter to ChatSearchPage', () {
      final src = File('lib/config/routes.dart').readAsStringSync();
      expect(src, contains("state.uri.queryParameters['tab']"));
      expect(src, contains('initialTab:'));
    });
  });
}
