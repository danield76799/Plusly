/// Herbouwt een Ogg/Opus-stroom tot een RFC-7845-conforme stroom.
///
/// Waarom: Androids `OggWriter` (MediaMuxer, gebruikt door de opname-plugin)
/// produceert structureel afwijkende stromen — de end-of-stream-vlag wordt
/// nooit gezet (AOSP zet `mReachedEOS` pas ná de laatste write) en de
/// granulepos komt van buffer-timestamps. Spelers met een strenge
/// Ogg/Opus-parser (de spraakspeler van WhatsApp) wijzen zo'n bestand af als
/// "er iets mis is met het audiobestand".
///
/// Deze herbouw levert: exacte OpusHead/OpusTags-pagina's, oplopende
/// granulepos op basis van de Opus-frame-inhoud (TOC), en de EOS-vlag op de
/// laatste pagina — met herberekende Ogg-CRC's.
library;

import 'dart:typed_data';

class OggOpusRepairResult {
  /// De herbouwde Ogg/Opus-stroom.
  final Uint8List bytes;

  /// Duur in milliseconden: (eindgranule − preSkip) / 48.
  final int durationMs;

  final int preSkip;
  final int channels;

  const OggOpusRepairResult({
    required this.bytes,
    required this.durationMs,
    required this.preSkip,
    required this.channels,
  });
}

class OggOpusRepair {
  OggOpusRepair._();

  /// Geeft `bytes` terug als RFC-7845-conforme Ogg/Opus-stroom.
  ///
  /// Werpt [FormatException] als de input geen Ogg/Opus-stroom is; de beller
  /// vangt dat en valt terug op het origineel.
  static OggOpusRepairResult repair(List<int> input) {
    final data = Uint8List.fromList(input);
    final pages = _parsePages(data);
    if (pages.isEmpty) throw const FormatException('geen Ogg-pagina\'s');

    final packets = _extractPackets(pages);
    if (packets.isEmpty) {
      throw const FormatException('geen pakketten in de Ogg-stroom');
    }

    // Pakket 0 = OpusHead (RFC 7845 sectie 5.1).
    final head = packets[0];
    if (head.length < 19 || !_startsWith(head, 'OpusHead')) {
      throw const FormatException('eerste pakket is geen OpusHead');
    }
    final version = head[8];
    if (version != 1) {
      throw FormatException('onbekende OpusHead-versie $version');
    }
    final channels = head[9];
    final preSkip = _u16(head, 10);

    // Bij channel mapping family 0 is OpusHead exact 19 bytes; Androids
    // schrijver plakt soms encoder-extra's achter de header — die horen niet
    // in het pakket.
    final canonicalHead = (head[18] == 0 && head.length > 19)
        ? Uint8List.sublistView(head, 0, 19)
        : head;

    // Pakket 1 = OpusTags (mag ontbreken; dan beginnen audio-pakketten daar).
    final audio = <Uint8List>[];
    for (var i = 1; i < packets.length; i++) {
      if (i == 1 && _startsWith(packets[i], 'OpusTags')) continue;
      audio.add(packets[i]);
    }

    // Eindgranule: de som van alle frames. Als de invoer een kleinere
    // eindgranule had (afgekapt laatste frame), neem die over.
    var totalSamples = 0;
    for (final p in audio) {
      totalSamples += _frameSamples(p[0]) * _frameCount(p);
    }
    final inputFinalGranule = pages.last.granulepos;
    if (inputFinalGranule > 0 &&
        inputFinalGranule <= totalSamples &&
        audio.isNotEmpty &&
        totalSamples - inputFinalGranule <
            _frameSamples(audio.last[0])) {
      // Het laatste frame is afgekapt; de invoer-granule kent de echte lengte.
      // Alleen overnemen bij plausibele padding (minder dan één frame) — een
      // verminkte granule (zoals Androids timestamp-berekening) wint dan van
      // de frame-som.
      totalSamples = inputFinalGranule;
    }
    final eindGranule = totalSamples;

    final serial = pages.first.bitstreamSerial;
    final out = BytesBuilder();

    // Pagina 0: OpusHead (BOS), pagina 1: OpusTags (RFC 7845 sectie 5).
    out.add(_writePage(
      packets: [canonicalHead],
      serial: serial,
      sequence: 0,
      granulepos: 0,
      headerType: 0x02, // BOS
    ));
    out.add(_writePage(
      packets: [_buildOpusTags()],
      serial: serial,
      sequence: 1,
      granulepos: 0,
      headerType: 0x00,
    ));

    // Audio-pagina's: granulepos = samplepositie van het laatste op de pagina
    // voltooide pakket (RFC 7845 sectie 4), laatste pagina met EOS-vlag.
    var seq = 2;
    var cursor = 0;
    var running = 0;
    final batch = <Uint8List>[];
    var batchSamples = 0;

    void flush({required bool eos}) {
      if (batch.isEmpty) return;
      final vorigeStand = running;
      running += batchSamples;
      var granule = running;
      if (eos && eindGranule < running) {
        // Afgekapt laatste frame: de (gevalideerde) eindgranule is leidend,
        // maar nooit vóór de vorige pagina (monotoon blijft verplicht).
        granule = eindGranule < vorigeStand ? vorigeStand : eindGranule;
      }
      out.add(_writePage(
        packets: List<Uint8List>.from(batch),
        serial: serial,
        sequence: seq++,
        granulepos: granule,
        headerType: eos ? 0x04 : 0x00,
      ));
      batch.clear();
      batchSamples = 0;
    }

    while (cursor < audio.length) {
      final p = audio[cursor];
      final samples = _frameSamples(p[0]) * _frameCount(p);
      batch.add(p);
      batchSamples += samples;
      cursor++;
      final isLast = cursor == audio.length;
      if (isLast || batch.length >= 40) {
        flush(eos: isLast);
      }
    }
    if (batch.isNotEmpty) flush(eos: true);

    return OggOpusRepairResult(
      bytes: out.toBytes(),
      durationMs: (totalSamples - preSkip) ~/ 48 < 0
          ? 0
          : (totalSamples - preSkip) ~/ 48,
      preSkip: preSkip,
      channels: channels,
    );
  }

  /// Verse OpusTags: handtekening, vendor en nul commentaren (RFC 7845 5.2).
  static Uint8List _buildOpusTags() {
    const vendor = 'Plusly';
    final b = BytesBuilder();
    b.add('OpusTags'.codeUnits);
    b.add(_u32Bytes(vendor.length));
    b.add(vendor.codeUnits);
    b.add(_u32Bytes(0));
    return b.toBytes();
  }

  // === Opus-frame-inhoud (RFC 6716 sectie 3) ==============================
  //
  // De frametabellen zijn EMPIRISCH gevalideerd tegen libopus/ffmpeg
  // (frame_duration 2.5/5/10/20/40/60): config 28–31 leveren 2.5/5/10/20 ms,
  // en het aantalframes-veld bij code 3 bevat het exacte aantal frames.

  /// Aantal samples per frame @ 48 kHz voor het TOC-byte [toc].
  static int _frameSamples(int toc) {
    final config = toc >> 3;
    if (config < 12) {
      // SILK: 10, 20, 40, 60 ms.
      return 480 << (config & 3);
    }
    if (config < 16) {
      // Hybride: 10, 20 ms.
      return 480 << (config & 1);
    }
    // CELT: 2.5, 5, 10, 20 ms.
    return 120 << (config & 3);
  }

  /// Aantal frames in [packet] (RFC 6716 sectie 3.2).
  static int _frameCount(Uint8List packet) {
    if (packet.isEmpty) return 0;
    final s = packet[0] & 0x03;
    switch (s) {
      case 0:
        return 1;
      case 1:
      case 2:
        return 2;
      default:
        if (packet.length < 2) return 1;
        final code = packet[1];
        if (code < 252) return code;
        if (code < 255) return code - 252 + 2;
        if (packet.length >= 4) return packet[2] | (packet[3] << 8);
        return 1;
    }
  }

  // === Ogg-inslag (RFC 3533) ==============================================

  static List<_OggPage> _parsePages(Uint8List data) {
    final pages = <_OggPage>[];
    var i = 0;
    while (i + 27 <= data.length) {
      if (data[i] != 0x4f ||
          data[i + 1] != 0x67 ||
          data[i + 2] != 0x67 ||
          data[i + 3] != 0x53) {
        i++;
        continue;
      }
      final nseg = data[i + 26];
      if (i + 27 + nseg > data.length) break;
      final lacing = Uint8List.sublistView(data, i + 27, i + 27 + nseg);
      var bodyLen = 0;
      for (final l in lacing) {
        bodyLen += l;
      }
      final bodyStart = i + 27 + nseg;
      if (bodyStart + bodyLen > data.length) break;
      pages.add(_OggPage(
        headerType: data[i + 5],
        granulepos: _i64(data, i + 6),
        bitstreamSerial: _u32(data, i + 14),
        sequence: _u32(data, i + 18),
        lacing: Uint8List.fromList(lacing),
        body: Uint8List.sublistView(data, bodyStart, bodyStart + bodyLen),
      ));
      i = bodyStart + bodyLen;
    }
    return pages;
  }

  /// Pakketten over pagina's heen samenvoegen (lacing < 255 sluit een pakket).
  static List<Uint8List> _extractPackets(List<_OggPage> pages) {
    final out = <Uint8List>[];
    final cur = BytesBuilder();
    for (final page in pages) {
      var off = 0;
      for (final l in page.lacing) {
        cur.add(Uint8List.sublistView(page.body, off, off + l));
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

  static Uint8List _writePage({
    required List<Uint8List> packets,
    required int serial,
    required int sequence,
    required int granulepos,
    required int headerType,
  }) {
    // Lacing: elk pakket in segmenten van 255 + rest; < 255 sluit af.
    final lacing = <int>[];
    final body = BytesBuilder();
    for (final p in packets) {
      body.add(p);
      var len = p.length;
      while (len >= 255) {
        lacing.add(255);
        len -= 255;
      }
      lacing.add(len);
    }
    if (lacing.length > 255) {
      throw ArgumentError('te veel segmenten voor één pagina');
    }

    final page = BytesBuilder();
    page.add('OggS'.codeUnits);
    page.add(const [0]); // versie
    page.add([headerType]);
    page.add(_i64Bytes(granulepos));
    page.add(_u32Bytes(serial));
    page.add(_u32Bytes(sequence));
    page.add(const [0, 0, 0, 0]); // CRC, hieronder berekend
    page.add([lacing.length]);
    page.add(lacing);
    page.add(body.toBytes());

    final bytes = page.toBytes();
    final crc = oggCrc(bytes);
    bytes[22] = crc & 0xff;
    bytes[23] = (crc >> 8) & 0xff;
    bytes[24] = (crc >> 16) & 0xff;
    bytes[25] = (crc >> 24) & 0xff;
    return bytes;
  }

  /// Ogg-CRC32: polynoom 0x04C11DB7, niet-gereflecteerd, init 0, geen xorout.
  static int oggCrc(Uint8List data) {
    var crc = 0;
    for (final b in data) {
      crc ^= b << 24;
      for (var k = 0; k < 8; k++) {
        crc = (crc & 0x80000000) != 0
            ? ((crc << 1) ^ 0x04c11db7) & 0xffffffff
            : (crc << 1) & 0xffffffff;
      }
    }
    return crc;
  }

  static bool _startsWith(Uint8List b, String ascii) {
    if (b.length < ascii.length) return false;
    for (var i = 0; i < ascii.length; i++) {
      if (b[i] != ascii.codeUnitAt(i)) return false;
    }
    return true;
  }

  static int _u16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);
  static int _u32(Uint8List b, int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);
  static int _i64(Uint8List b, int o) {
    var v = 0;
    for (var k = 7; k >= 0; k--) {
      v = (v << 8) | b[o + k];
    }
    return v;
  }

  static List<int> _u32Bytes(int v) => [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff];
  static List<int> _i64Bytes(int v) {
    final out = <int>[];
    var x = v;
    for (var k = 0; k < 8; k++) {
      out.add(x & 0xff);
      x >>= 8;
    }
    return out;
  }
}

class _OggPage {
  final int headerType;
  final int granulepos;
  final int bitstreamSerial;
  final int sequence;
  final Uint8List lacing;
  final Uint8List body;

  const _OggPage({
    required this.headerType,
    required this.granulepos,
    required this.bitstreamSerial,
    required this.sequence,
    required this.lacing,
    required this.body,
  });
}
