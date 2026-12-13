import '../pages/chat/events/contact_bubble.dart';

/// Bouwt de inhoud van een contactbericht (`m.contact`).
///
/// Dit is het contract met `lib/pages/chat/events/contact_bubble.dart`
/// (weergave) en met ontvangers: vorm veranderen = berichten breken.
Map<String, dynamic> bouwContactInhoud({
  required String naam,
  String? matrixId,
  String? telefoon,
  String? email,
}) {
  final contact = <String, dynamic>{
    'display_name': naam,
    if (matrixId != null && matrixId.trim().isNotEmpty)
      'matrix_id': matrixId.trim(),
    if (telefoon != null && telefoon.trim().isNotEmpty)
      'phone': telefoon.trim(),
    if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
  };
  return {
    'msgtype': contactMessageType,
    'body': naam,
    'm.contact': contact,
  };
}

/// Regeleinde voor vCard: CRLF (13, 10) — verplicht door RFC 2426.
String get vcardRegelEinde => String.fromCharCodes(const [13, 10]);

/// Bouwt een vCard 3.0 voor delen als bestand.
///
/// Bruggen (WhatsApp, Telegram) kunnen `m.contact` niet omzetten — het
/// bericht strandt dan met "unsupported message type m.contact". Een
/// vCard-bijlage zetten ze wél om naar een contactkaart.
String bouwVcard({
  required String naam,
  String? matrixId,
  String? telefoon,
  String? email,
}) {
  final regels = <String>[
    'BEGIN:VCARD',
    'VERSION:3.0',
    'N:${_escapeVcard(naam)};;;;',
    'FN:${_escapeVcard(naam)}',
    if (telefoon != null && telefoon.trim().isNotEmpty)
      'TEL;TYPE=CELL:${_escapeVcard(telefoon.trim())}',
    if (email != null && email.trim().isNotEmpty)
      'EMAIL;TYPE=HOME:${_escapeVcard(email.trim())}',
    if (matrixId != null && matrixId.trim().isNotEmpty)
      'URL:https://matrix.to/#/${matrixId.trim()}',
    'END:VCARD',
  ];
  return regels.join(vcardRegelEinde) + vcardRegelEinde;
}

/// Escapet de tekens die in vCard-waarden beschermd zijn (RFC 2426):
/// backslash, puntkomma, komma en regeleinde. Bewust met charCodes
/// zodat er nergens een ontsnapte backslash in de bron staat.
String _escapeVcard(String waarde) {
  final uit = StringBuffer();
  for (final rune in waarde.runes) {
    switch (rune) {
      case 0x5C: // backslash -> twee backslashes
        uit.write(String.fromCharCodes(const [92, 92]));
        break;
      case 0x3B: // puntkomma
        uit.write(String.fromCharCodes(const [92, 59]));
        break;
      case 0x2C: // komma
        uit.write(String.fromCharCodes(const [92, 44]));
        break;
      case 0x0A: // regeleinde
        uit.write(String.fromCharCodes(const [92, 110]));
        break;
      default:
        uit.writeCharCode(rune);
    }
  }
  return uit.toString();
}

/// Bestandsnaam voor het vCard-bestand, zonder pad-tekens.
String vcardBestandsnaam(String naam) {
  final ongewenst = RegExp('[/${String.fromCharCode(92)}:*?"<>|]');
  final schoon = naam.replaceAll(ongewenst, ' ').trim();
  return '${schoon.isEmpty ? 'contact' : schoon}.vcf';
}
