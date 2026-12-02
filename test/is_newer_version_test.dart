// Regressietests voor de versievergelijking in de update-check.
//
// Twee versieschalen bestaan naast elkaar:
// - tag-schaal (release-tag, plusly-version.txt): pubspec + 2000, bv 25629.
// - app-schaal: de GitHub-release-APK rapporteert versionCode == tag (25629,
//   geverifieerd met aapt op de gepubliceerde APK), de Play Store-AAB
//   rapporteert het pubspec-nummer (23629).
// Het verschil tussen "geinstalleerd" en "aangeboden" is dus 0, 2000, of
// 1999/2001 als de ene kant recenter is. De vergelijking mag nooit vals
// "update beschikbaar" tonen (dat was de bug: de melding bleef terugkomen).

import 'package:flutter_test/flutter_test.dart';

import 'package:Pulsly/utils/check_updates.dart';

void main() {
  group('isNewerVersion', () {
    test('GitHub-APK-gebruiker: tag == app-versie is geen update', () {
      // APK van tag 25629 rapporteert 1.4.17+25629 (aapt-bewezen).
      expect(isNewerVersion('1.4.17+25629', '1.4.17+25629'), isFalse);
      expect(isNewerVersion('v1.4.17+25629', '1.4.17+25629'), isFalse);
    });

    test('Play-gebruiker: zelfde release met 2000-offset is geen update', () {
      // Play-AAB van pubspec 23629 = tag 25629.
      expect(isNewerVersion('1.4.17+25629', '1.4.17+23629'), isFalse);
    });

    test('Play-gebruiker recenter dan de tag: geen valse melding', () {
      // Play-versie 23630 (tag 25630) terwijl txt nog 25629 toont.
      // Verschil 1999 — de oude code meldde hier vals een update.
      expect(isNewerVersion('1.4.17+25629', '1.4.17+23630'), isFalse);
    });

    test('een oudere release is geen update', () {
      expect(isNewerVersion('1.4.17+25628', '1.4.17+25629'), isFalse);
      expect(isNewerVersion('1.4.17+25628', '1.4.17+23629'), isFalse);
    });

    test('een echt nieuwere release wordt wel herkend', () {
      // Nieuwere tag 25630 tegen GitHub-APK 25629.
      expect(isNewerVersion('1.4.17+25630', '1.4.17+25629'), isTrue);
      // Nieuwere tag 25630 tegen Play-versie 23629 (offset-interpretatie).
      expect(isNewerVersion('1.4.17+25630', '1.4.17+23629'), isTrue);
    });

    test('onleesbare eigen versie geeft nooit een valse update-melding', () {
      expect(isNewerVersion('1.4.17+25629', 'Unknown'), isFalse);
      expect(isNewerVersion('1.4.17+25629', 'Web'), isFalse);
    });

    test('nieuwe semver is altijd een update', () {
      expect(isNewerVersion('1.5.0+25629', '1.4.17+25629'), isTrue);
      expect(isNewerVersion('1.5.0', '1.4.17+23629'), isTrue);
    });
  });
}
