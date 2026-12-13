import 'package:flutter_test/flutter_test.dart';

import 'package:Pulsly/pages/chat/events/contact_bubble.dart';
import 'package:Pulsly/utils/contact_inhoud.dart';
import 'package:Pulsly/utils/contacts_service.dart';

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
}
