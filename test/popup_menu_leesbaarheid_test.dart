// Regressie voor het onleesbare popupmenu in licht thema.
//
// Het accountmenu wordt vanuit de AppBar geopend. De tekst erfde de witte
// toolbar-tekstkleur, terwijl de menu-achtergrond licht bleef. Deze test
// controleert dat het popupMenuTheme altijd onSurface-tekst op een contrasterende
// achtergrond zet, in licht én donker thema.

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
    testWidgets('menu-item in AppBar erft geen witte tekst ($brightness)', (
      tester,
    ) async {
      late ThemeData theme;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(400, 800)),
          child: Builder(
            builder: (context) {
              theme = FluffyThemes.buildTheme(context, brightness);
              return MaterialApp(
                theme: theme,
                home: Scaffold(
                  appBar: AppBar(
                    actions: [
                      PopupMenuButton<Object>(
                        itemBuilder: (context) => [
                          PopupMenuItem<Object>(
                            value: 'test',
                            child: Text(
                              'Testmenu',
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).textTheme.titleMedium!.color,
                              ),
                            ),
                          ),
                          const PopupMenuItem<Object>(
                            value: 'plain',
                            child: Text('Gewoon menu-item'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.byType(PopupMenuButton<Object>));
      await tester.pumpAndSettle();

      final richTexts = tester
          .widgetList<RichText>(
            find.descendant(
              of: find.byType(PopupMenuItem<Object>),
              matching: find.byType(RichText),
            ),
          )
          .where(
            (widget) =>
                widget.text.toPlainText() == 'Gewoon menu-item',
          );
      expect(richTexts, isNotEmpty);
      expect(
        richTexts.first.text.style?.color,
        theme.colorScheme.onSurface,
        reason: 'de menu-tekst mag niet de witte AppBar-kleur erven',
      );
    });
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('popupmenu-tekst is onSurface in $brightness', (tester) async {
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

      final popup = theme.popupMenuTheme;
      final tekstKleur =
          popup.labelTextStyle?.resolve(<WidgetState>{})?.color ??
          popup.textStyle?.color;
      final achtergrond = popup.color ?? theme.colorScheme.surfaceContainerHigh;

      expect(tekstKleur, theme.colorScheme.onSurface);
      expect(
        _contrast(tekstKleur!, achtergrond),
        greaterThanOrEqualTo(4.5),
        reason: 'menu-tekst moet WCAG AA halen op de menu-achtergrond',
      );
    });
  }
}
