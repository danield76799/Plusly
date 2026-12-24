// Regressie voor de leesbaarheid van de zoekbalk en tabbladen in de kop.
//
// De zoekbalk kreeg de witte AppBar-tekstkleur terwijl de vulling licht
// (secondaryContainer) is; getypte tekst werd daardoor onleesbaar. De
// inactieve tabbladen gebruikten onSurface op 60% op de groene kop.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';

double _kanaal(int v) {
  final s = v / 255.0;
  return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
}

double _luminantie(Color c) {
  final argb = c.toARGB32();
  return 0.2126 * _kanaal((argb >> 16) & 0xff) +
      0.7152 * _kanaal((argb >> 8) & 0xff) +
      0.0722 * _kanaal(argb & 0xff);
}

double _contrast(Color a, Color b) {
  final l1 = _luminantie(a);
  final l2 = _luminantie(b);
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('koptekst en zoekbalk halen AA in $brightness', (tester) async {
      late ThemeData theme;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(400, 800)),
          child: Builder(
            builder: (context) {
              theme = FluffyThemes.buildTheme(context, brightness);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final cs = theme.colorScheme;
      expect(
        _contrast(cs.onSecondaryContainer, cs.secondaryContainer),
        greaterThanOrEqualTo(4.5),
        reason: 'getypte zoektekst en serverlabel moeten leesbaar zijn',
      );
      expect(
        _contrast(cs.onPrimaryContainer, cs.primaryContainer),
        greaterThanOrEqualTo(4.5),
        reason: 'het actieve tabblad gebruikt primaryContainer als achtergrond',
      );

      final header = theme.appBarTheme.backgroundColor;
      final onHeader = theme.appBarTheme.foregroundColor;
      if (header != null && onHeader != null) {
        expect(
          _contrast(onHeader, header),
          greaterThanOrEqualTo(4.5),
          reason: 'inactieve tabbladen staan op de AppBar-achtergrond',
        );
      }
    });
  }

  test('de header gebruikt de AppBar-voorgrond en expliciete zoekkleur', () {
    final bron =
        File('lib/pages/chat_list/chat_list_header.dart').readAsStringSync();
    expect(
      bron.contains('theme.appBarTheme.foregroundColor ?? theme.colorScheme.onSurface'),
      isTrue,
    );
    expect(
      bron.contains('fontSize: 14,\n                              color: theme.colorScheme.onSecondaryContainer'),
      isTrue,
    );
    expect(
      bron.contains('foregroundColor: theme\n                                                  .colorScheme\n                                                  .onSecondaryContainer'),
      isTrue,
    );
    expect(bron.contains('theme.colorScheme.onSurface\n                                            .withValues(alpha: 0.6)'), isFalse);
  });
}
