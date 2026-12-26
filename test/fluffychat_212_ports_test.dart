import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('ImageBubble ondersteunt MSC4193 spoiler-blur zonder false als spoiler te zien', () {
    final source = _stripComments(
      File('lib/pages/chat/events/image_bubble.dart').readAsStringSync(),
    );
    expect(source, contains("'org.matrix.msc4193.spoiler'"));
    expect(source, contains('==\n                        true'));
    expect(source, contains('ImageFilter.blur('));
    expect(source, contains('_SpoilerMediaWrapper'));
  });

  test('SendFileDialog biedt een spoiler-schakelaar en verstuurt MSC4193', () {
    final source = _stripComments(
      File('lib/pages/chat/send_file_dialog.dart').readAsStringSync(),
    );
    expect(source, contains('bool isSpoiler = false;'));
    expect(source, contains("'org.matrix.msc4193.spoiler'"));
    expect(source, contains("'Markeer als spoiler'"));
  });

  test('NewGroup ondersteunt direct uitnodigen van deelnemers tijdens aanmaken', () {
    final ctrl = _stripComments(
      File('lib/pages/new_group/new_group.dart').readAsStringSync(),
    );
    final view = _stripComments(
      File('lib/pages/new_group/new_group_view.dart').readAsStringSync(),
    );
    expect(ctrl, contains('invitedUserIds'));
    expect(ctrl, contains('toggleInviteUser'));
    expect(ctrl, contains('invite: invitedUserIds.isNotEmpty'));
    expect(view, contains('FilterChip('));
    expect(view, contains('Deelnemers uitnodigen'));
  });
}
