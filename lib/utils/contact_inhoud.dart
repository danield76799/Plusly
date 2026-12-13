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
