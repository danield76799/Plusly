import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:Pulsly/pages/chat/events/contact_bubble.dart';
import 'package:Pulsly/utils/contact_inhoud.dart';
import 'package:Pulsly/utils/contacts_service.dart';

/// Verwachte waarden opgebouwd met charCodes: geen ontsnapte backslashes in
/// de bron van deze test (dat ging eerder mis en sloeg de parser overhoop).
final String crlf = String.fromCharCodes(const [13, 10]);
final String escBackslash = String.fromCharCodes(const [92, 92]);
final String escPuntkomma = String.fromCharCodes(const [92, 59]);
final String escKomma = String.fromCharCodes(const [92, 44]);
final String backslash = String.fromCharCode(92);

void main() {
  group('bouwContactInhoud', () {
    test('bouwt het m.contact-bericht en trimt de velden', () {
      final inhoud = bouwContactInhoud(
        naam: 'Ada',
        matrixId: ' @ada:example.org ',
        telefoon: ' +31 6 1234 ',
        email: '',
      );
      expect(inhoud['msgtype'], contactMessageType);
      expect(inhoud['body'], 'Ada');

      final contact = inhoud['m.contact'] as Map<String, dynamic>;
      expect(contact['display_name'], 'Ada');
      expect(contact['matrix_id'], '@ada:example.org');
      expect(contact['phone'], '+31 6 1234');
      // Lege velden horen niet in de payload.
      expect(contact.containsKey('email'), isFalse);
    });

    test('alleen naam is genoeg', () {
      final inhoud = bouwContactInhoud(naam: 'Ada');
      final contact = inhoud['m.contact'] as Map<String, dynamic>;
      expect(contact.keys, ['display_name']);
    });
  });

  group('DeviceContact.fromMap — contract met ContactsChannel.kt', () {
    // De Kotlin-kant (android/.../ContactsChannel.kt) geeft precies deze
    // sleutels terug: id, name, phones, emails. Verandert een van beide
    // kanten, dan moet dit breken (niet stil een lege lijst tonen).
    test('leest de velden zoals Android ze teruggeeft', () {
      final c = DeviceContact.fromMap({
        'id': '42',
        'name': 'Ada Lovelace',
        'phones': ['+31612345678'],
        'emails': ['ada@example.org'],
      });
      expect(c.id, '42');
      expect(c.name, 'Ada Lovelace');
      expect(c.primaryPhone, '+31612345678');
      expect(c.primaryEmail, 'ada@example.org');
    });

    test('ontbrekende velden vallen netjes terug', () {
      final c = DeviceContact.fromMap(const {'id': '7'});
      expect(c.name, '');
      expect(c.primaryPhone, isNull);
      expect(c.primaryEmail, isNull);
    });
  });

  group('bouwVcard', () {
    test('bouwt een geldige vCard 3.0 met CRLF-regels', () {
      final vcf = bouwVcard(
        naam: 'Ada',
        matrixId: '@ada:example.org',
        telefoon: '+31612345678',
        email: 'ada@example.org',
      );
      expect(vcf, startsWith('BEGIN:VCARD$crlf'));
      expect(vcf, endsWith('END:VCARD$crlf'));
      expect(vcf, contains('VERSION:3.0'));
      expect(vcf, contains('FN:Ada'));
      expect(vcf, contains('TEL;TYPE=CELL:+31612345678'));
      expect(vcf, contains('EMAIL;TYPE=HOME:ada@example.org'));
      expect(vcf, contains('URL:https://matrix.to/#/@ada:example.org'));
    });

    test('laat lege velden weg', () {
      final vcf = bouwVcard(naam: 'Ada');
      expect(vcf, isNot(contains('TEL')));
      expect(vcf, isNot(contains('EMAIL')));
      expect(vcf, isNot(contains('URL')));
    });

    test('escapet de beschermde vCard-tekens', () {
          final vcf = bouwVcard(naam: 'Ada, Jr; $backslash');
          expect(vcf, contains('FN:Ada$escKomma Jr$escPuntkomma $escBackslash'));
          // De ruwe tekens mogen niet ontsnapt blijven.
          expect(vcf.contains('FN:Ada, Jr;'), isFalse);
        });

    test('bestandsnaam zonder pad-tekens', () {
      expect(vcardBestandsnaam('Ada/Jr:*'), 'Ada Jr.vcf');
      expect(vcardBestandsnaam('  '), 'contact.vcf');
    });
  });

  group('de brugveilige route', () {
    test('gebrugde kamers sturen vCard, echte kamers m.contact', () {
      final code =
          File('lib/pages/chat/send_contact_dialog.dart').readAsStringSync();
      expect(code, contains('getBridgeType(widget.room)'));
      expect(code, contains('bouwVcard('));
      expect(code, contains("'text/vcard'"));
      expect(code, contains('bouwContactInhoud('));
    });
  });
}
