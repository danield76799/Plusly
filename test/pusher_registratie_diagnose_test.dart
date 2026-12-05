// Borgt dat de push-diagnose laat zien wat de pusher-registratie op de
// homeserver deed - het gat dat de dump van 05-12-202 onoplosbaar maakte:
// er kwam sinds 07:05 geen enkele push meer binnen (geen push_received),
// maar de diagnose kon niet uitwijzen of de pusher überhaupt geregistreerd
// stond, en op welk ntfy-topic hij wees.
//
// Regels:
// 1. Elke uitkomst van setupPusher komt in de push-diagnose:
//    pusher_already_set (server had hem al), pusher_registered (vers
//    gezet) of pusher_register_failed (met foutmelding).
// 2. Het event bevat het TOPIC uit de pushkey, zodat een topic-mismatch
//    tussen pusher en ntfy-abonnement zichtbaar wordt.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final bgPush = File('lib/utils/background_push.dart').readAsStringSync();

  group('pusher-registratie zichtbaar in de push-diagnose', () {
    test('elke uitkomst van setupPusher logt een event', () {
      expect(
        bgPush.contains("'pusher_already_set'"),
        isTrue,
        reason: 'de server heeft al een kloppende pusher - dat is nu '
            'onzichtbaar en precies het onderscheid dat we nodig hebben',
      );
      expect(
        bgPush.contains("'pusher_registered'"),
        isTrue,
        reason: 'een vers geplaatste pusher moet zichtbaar zijn',
      );
      expect(
        bgPush.contains("'pusher_register_failed'"),
        isTrue,
        reason: 'een stille registratiefout verscheen nergens in de dump',
      );
    });

    test('de events bevatten het topic uit de pushkey', () {
      expect(
        bgPush.contains(".split('/').last.split('?').first"),
        isTrue,
        reason: 'het topic (upXXXX) maakt een topic-mismatch zichtbaar',
      );
    });
  });
}
