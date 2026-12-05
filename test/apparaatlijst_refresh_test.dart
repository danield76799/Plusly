// Borgt de fix van 05-12-2026: de apparaatlijst ververste niet na het
// sluiten van de externe accountpagina.
//
// GEMETEN: url_launcher_android (6.3.33, UrlLauncher.java) completeert de
// toekomst van launchUrlString bij het OPENEN van de Custom Tab
// (startActivity, fire-and-forget), niet bij sluiten. De eerdere
// `await launchUrlString(...); reload();` ververste de lijst dus terwijl
// de gebruiker nog ín de accountpagina zat — na het verwijderen van
// apparaten stond de oude lijst er nog.
//
// Regels:
// 1. De verversing gebeurt op AppLifecycleState.resumed (de Flutter-activity
//    resume't pas als de accountpagina wordt gesloten), achter een vlag.
// 2. Geen directe reload() na de await meer.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final bron = File(
    'lib/pages/device_settings/device_settings.dart',
  ).readAsStringSync();

  group('apparaatlijst verversen na accountpagina', () {
    test('de controller luistert naar app-lifecycle-resume', () {
      expect(
        bron.contains('with WidgetsBindingObserver'),
        isTrue,
        reason: 'zonder observer krijgt de pagina de resume niet mee',
      );
      expect(
        RegExp(
          r'didChangeAppLifecycleState\([\s\S]{0,200}AppLifecycleState\.resumed',
        ).hasMatch(bron),
        isTrue,
        reason:
            'alleen een resume betekent dat de accountpagina gesloten is',
      );
    });

    test('de vlag staat vóór het openen van de pagina', () {
      final vlag = bron.indexOf('_accountPageOpen = true');
      final open = bron.indexOf('launchUrlString(');
      expect(vlag, greaterThan(0), reason: 'de vlag moet bestaan');
      expect(
        vlag,
        lessThan(open),
        reason: 'de vlag moet vóór het openen gezet worden',
      );
    });

    test('de directe reload na de launch-attempt is weg', () {
      final tak = bron.substring(bron.indexOf('accountManageUrl != null'));
      final naLaunch = tak.indexOf('launchUrlString(');
      expect(naLaunch, greaterThan(0));
      final venster = tak.substring(naLaunch, naLaunch + 400);
      expect(
        venster.contains('reload()'),
        isFalse,
        reason:
            'reload direct na de await laat de OUDE lijst zien (gemeten); '
            'de verversing hoort op de resume',
      );
    });
  });
}
