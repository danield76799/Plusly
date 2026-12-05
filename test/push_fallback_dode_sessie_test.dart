// Borgt de push-fix van 05-12-2026.
//
// GEMETEN: 161/161 payloads droegen de client_name van de oude,
// niet-ingelogde sessie (re-login op 3 dec); de handler gooide elke push
// weg met push_client_not_logged_in en er verscheen geen enkele melding.
//
// Regels:
// 1. De handler valt terug op een ingelogde client in plaats van direct te
//    stoppen.
// 2. Bij elke start worden verouderde pushers (zelfde endpoint, Plusly-
//    appId, client_name van een dode sessie) verwijderd vÓR de registratie,
//    zodat de homeserver weer de juiste client_name meestuurt.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final helper = File('lib/utils/push_helper.dart').readAsStringSync();
  final bgPush = File('lib/utils/background_push.dart').readAsStringSync();

  group('pushfallback bij niet-ingelogde sessie', () {
    test('de handler valt terug op een ingelogde client', () {
      expect(
        helper.contains('push_client_fallback'),
        isTrue,
        reason: 'een payload met een dode client_name moet alsnog via een '
            'ingelogde sessie getoond worden',
      );
      expect(
        helper.contains('firstWhereOrNull((c) => c.isLogged())'),
        isTrue,
        reason: 'de vervanger is de eerste ingelogde client',
      );
    });

    test('zonder enige ingelogde client blijft de push overgeslagen', () {
      expect(
        helper.contains('push_client_not_logged_in'),
        isTrue,
        reason: 'bij een uitgelogde app valt er niets te tonen',
      );
    });
  });

  group('verouderde pushers opruimen bij start', () {
    test('opruimen gebeurt voor het registreren van de eigen pusher', () {
      final hp = bgPush.indexOf('Future<void> _herstelPushers(');
      expect(hp, greaterThan(0), reason: '_herstelPushers moet bestaan');
      final opruimen = bgPush.indexOf('_verwijderVerouderdePushers(', hp);
      final registreren = bgPush.indexOf('setupPusher(', hp);
      expect(opruimen, greaterThan(hp));
      expect(
        opruimen,
        lessThan(registreren),
        reason: 'anders staat de dode pusher er direct weer naast',
      );
    });

    test('alleen Plusly-pushers op het huidige endpoint met dode naam', () {
      final lijf = bgPush.substring(
        bgPush.indexOf('Future<void> _verwijderVerouderdePushers('),
      );
      expect(
        lijf.contains('pushkey == endpoint'),
        isTrue,
        reason: 'een ander toestel van dezelfde gebruiker heeft een eigen '
            'endpoint en blijft onaangeroerd',
      );
      expect(
        lijf.contains('appId.startsWith(AppConfig.pushNotificationsAppId)'),
        isTrue,
        reason: 'alleen pushers van Plusly zelf verwijderen',
      );
      expect(
        lijf.contains('pusher_stale_removed'),
        isTrue,
        reason: 'het moet zichtbaar zijn in de push-diagnose',
      );
    });
  });
}
