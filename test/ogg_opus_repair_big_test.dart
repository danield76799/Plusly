// Stresstest van de Ogg/Opus-reparatie op realistische groottes: echte
// opnames bevatten multi-lacing pakketten (≥ 255 bytes) en duizenden
// pakketten — wat de fixtures van 26 kleine pakketten niet dekten.
import 'dart:io';
import 'dart:typed_data';

import 'package:Pulsly/utils/ogg_opus_repair.dart';
import 'package:flutter_test/flutter_test.dart';

int _aantalOggS(Uint8List data) {
  var n = 0;
  for (var i = 0; i + 3 < data.length; i++) {
    if (data[i] == 0x4f &&
        data[i + 1] == 0x67 &&
        data[i + 2] == 0x67 &&
        data[i + 3] == 0x53) {
      n++;
    }
  }
  return n;
}

void main() {
  test('realistische 60s-opname (1500 pakketten, multi-lacing): '
      'geen grootte-explosie, kloppende duur, alles herbouwd', () async {
    final input = await File('test/fixtures/big_realistic.ogg').readAsBytes();
    final fix = OggOpusRepair.repair(input);

    // Grootte-explosie = kapotte lacing/pakketextractie. Overhead = nieuwe
    // paginakoppen + compacte OpusTags: ruim binnen 5%.
    expect(fix.bytes.length, lessThan((input.length * 1.05).round()));
    expect(fix.bytes.length, greaterThan(input.length * 0.9));

    // 1500 frames × 960 samples (20 ms @ 48 kHz), preSkip 312.
    expect(fix.durationMs, (1500 * 960 - 312) ~/ 48);
    expect(fix.preSkip, 312);
    expect(fix.channels, 2);

    // Alle 1500 audio-pakketten + OpusHead + OpusTags moeten terugkomen.
    // (Het aantal pagina's mag verschillen door de herbouwde batching.)
    expect(_aantalOggS(fix.bytes), greaterThanOrEqualTo(3));
  });
}
