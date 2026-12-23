// Regressietest voor de bredere berichtinvoer (WhatsApp-pariteit).
//
// De composer had drie knoppen binnen de pill (emoji links, paperclip en
// camera rechts), waardoor lange teksten in een smalle kolom van drie regels
// belandden. De camera verdwijnt nu zodra je typt, de knoppen zijn compacter
// en het veld groeit tot acht regels.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String row;

  setUpAll(() {
    row = File('lib/pages/chat/chat_input_row.dart').readAsStringSync();
  });

  test('het invoerveld groeit tot acht regels', () {
    expect(row.contains('maxLines: 8,'), isTrue);
  });

  test('de camera verdwijnt zodra er tekst staat', () {
    expect(
      row.contains('if (controller.sendController.text.isEmpty)'),
      isTrue,
      reason: 'cameraloze invoer geeft de typende gebruiker meer breedte',
    );
    final ifStart = row.indexOf(
      'if (controller.sendController.text.isEmpty)',
    );
    expect(ifStart, greaterThan(0));
    final cameraStart = row.indexOf('Icons.camera_alt_outlined', ifStart);
    expect(cameraStart, greaterThan(ifStart));
  });

  test('de knoppen in de pill zijn compacter', () {
    expect(row.contains('width: 40,'), isTrue);
    expect(row.contains('width: 36,'), isTrue);
    expect(row.contains('visualDensity: VisualDensity.compact'), isTrue);
  });

  test('de tussenruimte voor de verzendknop is kleiner', () {
    expect(row.contains('const SizedBox(width: 4),'), isTrue);
  });
}
