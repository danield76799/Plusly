// Reparatie van Ogg/Opus-stromen (WhatsApp-spraakberichten).
//
// Fixtures zijn echte libopus/ffmpeg-uitvoer (test/fixtures/), waarvan één
// bewust "AOSP-achtig" is verminkt: EOS-vlag weg en granule 1 frame te laag —
// precies de twee gebreken van Androids OggWriter.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:Pulsly/utils/ogg_opus_repair.dart';

/// Echte libopus-pagina (OpusHead, BOS) met de CRC op nul gezet. De
/// bijbehorende CRC is de originele van de encoder: 0x986d3667.
const _goldenPageB64 =
    'T2dnUwACAAAAAAAAAABLWridAAAAAAAAAAABE09wdXNIZWFkAQE4AYC7AAAAAAA=';
const _goldenCrc = 0x986d3667;

Uint8List _leesFixture(String naam) =>
    Uint8List.fromList(File('test/fixtures/$naam').readAsBytesSync());

class _Pagina {
  final int headerType;
  final int granulepos;
  final int sequence;
  final int crc;
  final List<int> lacing;
  final Uint8List body;
  const _Pagina({
    required this.headerType,
    required this.granulepos,
    required this.sequence,
    required this.crc,
    required this.lacing,
    required this.body,
  });
}

List<_Pagina> _parse(Uint8List data) {
  final out = <_Pagina>[];
  var i = 0;
  while (i + 27 <= data.length) {
    if (data[i] != 0x4f || data[i + 1] != 0x67 || data[i + 2] != 0x67) {
      i++;
      continue;
    }
    final nseg = data[i + 26];
    final lacing = data.sublist(i + 27, i + 27 + nseg);
    var bodyLen = 0;
    for (final l in lacing) {
      bodyLen += l;
    }
    final bodyStart = i + 27 + nseg;
    var granule = 0;
    for (var k = 7; k >= 0; k--) {
      granule = (granule << 8) | data[i + 6 + k];
    }
    final crc = data[i + 22] |
        (data[i + 23] << 8) |
        (data[i + 24] << 16) |
        (data[i + 25] << 24);
    out.add(_Pagina(
      headerType: data[i + 5],
      granulepos: granule,
      sequence: data[i + 18] | (data[i + 19] << 8),
      crc: crc,
      lacing: lacing,
      body: Uint8List.sublistView(data, bodyStart, bodyStart + bodyLen),
    ));
    i = bodyStart + bodyLen;
  }
  return out;
}

List<Uint8List> _pakketten(List<_Pagina> paginaList) {
  final out = <Uint8List>[];
  final cur = BytesBuilder();
  for (final p in paginaList) {
    var off = 0;
    for (final l in p.lacing) {
      cur.add(Uint8List.sublistView(p.body, off, off + l));
      off += l;
      if (l < 255) {
        out.add(cur.toBytes());
        cur.clear();
      }
    }
  }
  if (cur.length > 0) out.add(cur.toBytes());
  return out;
}

void main() {
  test('CRC voldoet aan de golden vector van een echte libopus-pagina', () {
    final page = base64.decode(_goldenPageB64);
    expect(OggOpusRepair.oggCrc(Uint8List.fromList(page)), _goldenCrc);
  });

  test('AOSP-achtig bestand: EOS terug, granules herbouwd, duur klopt', () {
    final input = _leesFixture('broken_aosp_like.ogg');
    // De invoer is inderdaad kapot zoals bedoeld: geen EOS en een te lage
    // eindgranule (23352 i.p.v. 24960 framesom).
    final inputPaginas = _parse(input);
    expect(inputPaginas.last.headerType & 0x04, 0,
        reason: 'fixture mag geen EOS hebben');
    expect(inputPaginas.last.granulepos, 23352);

    final result = OggOpusRepair.repair(input);
    final paginaList = _parse(result.bytes);

    // EOS staat nu op de laatste pagina (het AOSP-gebrek).
    expect(paginaList.last.headerType & 0x04, 0x04);
    // BOS op de eerste, en paginanummers lopen op.
    expect(paginaList.first.headerType & 0x02, 0x02);
    for (var i = 1; i < paginaList.length; i++) {
      expect(paginaList[i].sequence, greaterThan(paginaList[i - 1].sequence));
    }
    // Granules zijn monotoon en de eindgranule is de framesom: de verminkte
    // invoerwaarde (verschil > één frame) terecht genegeerd.
    for (var i = 1; i < paginaList.length; i++) {
      expect(paginaList[i].granulepos,
          greaterThanOrEqualTo(paginaList[i - 1].granulepos));
    }
    expect(paginaList.last.granulepos, 24960);
    // Duur = (granule − preSkip) / 48.
    expect(result.preSkip, 312);
    expect(result.durationMs, (24960 - 312) ~/ 48);
  });

  test('goed bestand: referentie-granule en exacte duur blijven behouden', () {
    final input = _leesFixture('good_short.ogg');
    final result = OggOpusRepair.repair(input);

    expect(result.durationMs, 500, reason: 'fixture is 0,5 seconden');
    final paginaList = _parse(result.bytes);
    // Padding van 648 samples (< één frame) → de eindgranule van de
    // referentie-encoder (24312) blijft leidend.
    expect(paginaList.last.granulepos, 24312);
    expect(paginaList.last.headerType & 0x04, 0x04);

    // Audio-pakketten zijn byte-identiek overgezet (round-trip).
    final invoer = _pakketten(_parse(input))
        .where((p) => p.isNotEmpty && p[0] != 0x4f)
        .toList();
    final uitvoer = _pakketten(paginaList)
        .where((p) => p.isNotEmpty && p[0] != 0x4f)
        .toList();
    final invoerAudio =
        invoer.sublist(2); // na OpusHead en OpusTags
    final uitvoerAudio = uitvoer.sublist(2);
    expect(uitvoerAudio.length, invoerAudio.length);
    for (var i = 0; i < invoerAudio.length; i++) {
      expect(uitvoerAudio[i], equals(invoerAudio[i]),
          reason: 'audio-pakket $i wijkt af');
    }
  });

  test('elke uitvoerpagina draagt een geldige CRC', () {
    for (final naam in ['good_short.ogg', 'broken_aosp_like.ogg']) {
      final result = OggOpusRepair.repair(_leesFixture(naam));
      final data = result.bytes;
      for (final p in _parse(data)) {
        // Herbereken over de pagina met CRC-veld op nul.
        final start = _paginaStart(data, p);
        final kopie = Uint8List.fromList(data);
        kopie[start + 22] = 0;
        kopie[start + 23] = 0;
        kopie[start + 24] = 0;
        kopie[start + 25] = 0;
        final lengte = 27 + p.lacing.length + p.body.length;
        final berekend =
            OggOpusRepair.oggCrc(Uint8List.sublistView(kopie, start, start + lengte));
        expect(berekend, p.crc, reason: 'CRC-fout in $naam');
      }
    }
  });

  test('geen Ogg-invoer geeft een FormatException', () {
    expect(() => OggOpusRepair.repair([1, 2, 3, 4, 5]),
        throwsA(isA<FormatException>()));
    expect(() => OggOpusRepair.repair(const []),
        throwsA(isA<FormatException>()));
  });

  test('dump voor externe ffprobe-validatie (opt-in)', () {
    final dumpPad = Platform.environment['DUMP_REPAIRED'];
    if (dumpPad == null) return;
    for (final naam in ['good_short.ogg', 'broken_aosp_like.ogg']) {
      final result = OggOpusRepair.repair(_leesFixture(naam));
      File('$dumpPad/repaired_$naam').writeAsBytesSync(result.bytes);
    }
  });
}

int _paginaStart(Uint8List data, _Pagina doel) {
  var i = 0;
  while (i + 27 <= data.length) {
    if (data[i] != 0x4f || data[i + 1] != 0x67 || data[i + 2] != 0x67) {
      i++;
      continue;
    }
    final nseg = data[i + 26];
    final bodyLen = data.sublist(i + 27, i + 27 + nseg).fold<int>(0, (a, b) => a + b);
    final bodyStart = i + 27 + nseg;
    if (data[i + 22] == (doel.crc & 0xff) &&
        data[i + 18] | (data[i + 19] << 8) == doel.sequence) {
      return i;
    }
    i = bodyStart + bodyLen;
  }
  return -1;
}
