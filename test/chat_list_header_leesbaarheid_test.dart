// Regressietests voor leesbaarheid van de zoekbalk en tabbladen in de chatlijst-header.
//
// Controleert in zowel licht als donker thema (en mobiel vs. kolommodus):
// - zoektekst, servertekst en potloodicoon gebruiken expliciet onSecondaryContainer
//   met voldoende contrast op secondaryContainer;
// - inactieve tabbladen gebruiken de lichte AppBar-voorgrondkleur op de header
//   en onSurface in kolommodus;
// - het actieve tabblad gebruikt onPrimaryContainer op primaryContainer.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';

double _kanaal(int v) {
  final s = v / 255.0;
  return s <= 0.03928
      ? s / 12.92
      : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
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

  group('ChatListHeader contrasttokens', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets('zoekveld, actieve en inactieve tabs halen AA-contrast ($brightness)',
          (tester) async {
        late ThemeData mobileTheme;
        late ThemeData columnTheme;

        await tester.pumpWidget(
          Column(
            children: [
              MediaQuery(
                data: const MediaQueryData(size: Size(400, 800)),
                child: Builder(
                  builder: (context) {
                    mobileTheme = FluffyThemes.buildTheme(context, brightness);
                    return const SizedBox.shrink();
                  },
                ),
              ),
              MediaQuery(
                data: const MediaQueryData(size: Size(1200, 800)),
                child: Builder(
                  builder: (context) {
                    columnTheme = FluffyThemes.buildTheme(context, brightness);
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
          ),
        );

        // 1. Zoektekst, servertekst en potloodje: onSecondaryContainer op secondaryContainer.
        expect(
          _contrast(
            mobileTheme.colorScheme.onSecondaryContainer,
            mobileTheme.colorScheme.secondaryContainer,
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'zoekbalktekst moet minstens AA-contrast hebben ($brightness)',
        );

        // 2. Inactieve tabs op mobiele header: appBarTheme.foregroundColor op chatHeaderColor.
        expect(mobileTheme.appBarTheme.foregroundColor, isNotNull);
        expect(
          _contrast(
            mobileTheme.appBarTheme.foregroundColor!,
            mobileTheme.chatHeaderColor,
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'inactieve tabs op de groene/donkere header moeten AA halen ($brightness)',
        );

        // 3. In kolommodus is appBarTheme.foregroundColor null en geldt onSurface op surface.
        expect(columnTheme.appBarTheme.foregroundColor, isNull);
        expect(
          _contrast(
            columnTheme.colorScheme.onSurface,
            columnTheme.colorScheme.surface,
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'inactieve tabs in kolommodus moeten AA halen ($brightness)',
        );

        // 4. Actief tabblad: onPrimaryContainer op primaryContainer.
        expect(
          _contrast(
            mobileTheme.colorScheme.onPrimaryContainer,
            mobileTheme.colorScheme.primaryContainer,
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'actief tabblad moet AA-contrast hebben op de chip ($brightness)',
        );
      });
    }
  });

  group('ChatListHeader brontokens', () {
    test('zoekbalk en tabbladen gebruiken expliciete contrastkleuren', () {
      final header = File(
        'lib/pages/chat_list/chat_list_header.dart',
      ).readAsStringSync();
      final legacy = File(
        'lib/pages/chat_list/chat_list_legacy_header.dart',
      ).readAsStringSync();

      // Zoekveld + serverknop in hoofd- en legacy-header.
      expect(header, contains('color: theme.colorScheme.onSecondaryContainer'));
      expect(
        header,
        contains('foregroundColor: theme\n                                                  .colorScheme\n                                                  .onSecondaryContainer'),
      );
      expect(legacy, contains('color: theme.colorScheme.onSecondaryContainer'));
      expect(
        legacy,
        contains('foregroundColor:\n                                        theme.colorScheme.onSecondaryContainer'),
      );

      // Inactieve tabs: AppBar-voorgrondkleur op mobiel, onSurface in kolommodus.
      expect(header, contains('FluffyThemes.isColumnMode(context)'));
      expect(header, contains('theme.appBarTheme.foregroundColor'));
      expect(header, contains('theme.colorScheme.onSurface'));

      // Actief tabblad: onPrimaryContainer op de chip.
      expect(header, contains('theme.colorScheme.onPrimaryContainer'));
    });
  });
}
