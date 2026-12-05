// Borgt de fix van 05-12-2026: bij het uitloggen/verwijderen van een
// account bleef de pusher van dat account op de homeserver staan.
//
// GEMETEN: de push-dump van 05-12-2026 toonde 161/161 payloads met de
// client_name van een al verwijderd account. De logout-flow
// (matrix.dart, LoginState.loggedOut) ruimt alleen LOKAAL op: client uit
// de lijst, naam uit de store, database dicht. De pusher op de
// homeserver bleef staan en de server stuurde eeuwig pushes voor de
// dode account naar het ntfy-topic. Na de logout is de token ongeldig
// en kan niemand de pusher nog aanraken — vóór de logout is dus het
// enige moment.
//
// Regels:
// 1. De logout-actie verwijdert eerst de pushers van dit toestel voor
//    dat account, en roept daarna pas logout() aan.
// 2. Alleen pushers met het endpoint van DIT toestel en alleen
//    Plusly's eigen pushers: een tweede toestel met hetzelfde account
//    heeft een eigen topic (pushkey) en blijft onaangeroerd.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final bgPush = File('lib/utils/background_push.dart').readAsStringSync();
  final settings = File('lib/pages/settings/settings.dart').readAsStringSync();

  group('pushers opruimen bij logout', () {
    test('de logout-actie ruimt pushers op voor de eigenlijke logout', () {
      final opruimen = settings.indexOf('verwijderPushersVoorLogout');
      final logout = settings.indexOf('matrix.client.logout()');
      expect(
        opruimen,
        greaterThan(0),
        reason: 'de logout-actie moet de opruimstap aanroepen',
      );
      expect(logout, greaterThan(0));
      expect(
        opruimen,
        lessThan(logout),
        reason:
            'na de logout is de token ongeldig en kan de pusher van het '
            'account nooit meer worden verwijderd',
      );
    });

    test('alleen pushers van dit toestel en van Plusly zelf', () {
      final lijf = bgPush.substring(
        bgPush.indexOf('verwijderPushersVoorLogout'),
      );
      expect(
        lijf.contains('pusher.pushkey == endpoint'),
        isTrue,
        reason: 'een tweede toestel heeft een eigen topic en blijft staan',
      );
      expect(
        lijf.contains('appId.startsWith(AppConfig.pushNotificationsAppId)'),
        isTrue,
        reason: 'alleen pushers van Plusly zelf verwijderen',
      );
      expect(
        lijf.contains('pusher_logout_removed'),
        isTrue,
        reason: 'het moet zichtbaar zijn in de push-diagnose',
      );
    });
  });
}
