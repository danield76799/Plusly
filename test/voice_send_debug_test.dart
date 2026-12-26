// Het verstuurpad van een spraakbericht tot aan de SDK: reparatie →
// MatrixAudioFile → info/msgType. (De encryptie-stap draait op echte
// apparaten via flutter_rust_bridge en is in de test-omgeving niet
// beschikbaar.)
import 'dart:io';
import 'dart:typed_data';

import 'package:Pulsly/utils/ogg_opus_repair.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

void main() {
  test('verstuurpad: reparatie → MatrixAudioFile-info klopt', () async {
    final ruweBytes = await File('test/fixtures/good_short.ogg').readAsBytes();
    final fix = OggOpusRepair.repair(ruweBytes);
    final file = MatrixAudioFile(
      bytes: Uint8List.fromList(fix.bytes),
      name: 'voice_message_1700000000000.ogg',
      mimeType: 'audio/ogg; codecs=opus',
    );
    expect(file.msgType, 'm.audio');
    expect(file.info['mimetype'], 'audio/ogg; codecs=opus');
    expect(file.info['size'], fix.bytes.length);
  });
}
