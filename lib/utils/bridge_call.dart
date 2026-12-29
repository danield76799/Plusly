import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/bridge_utils.dart';

final _mxidPhoneRegex = RegExp(
  r'^@(?:whatsapp|signal|telegram|gmessages|sms|imessage)[_-]\+?([1-9][0-9]{6,14}):',
  caseSensitive: false,
);
final _textPhoneRegex = RegExp(r'(?:\+|00)([1-9][0-9\s\-().]{6,18})');

/// Haalt een genormaliseerd E.164-telefoonnummer (+316...) uit een bridge-MXID.
String? extractPhoneNumberFromMxid(String? mxid) {
  if (mxid == null || mxid.isEmpty) return null;
  final match = _mxidPhoneRegex.firstMatch(mxid);
  if (match == null) return null;
  return '+${match.group(1)}';
}

/// Haalt een genormaliseerd E.164-telefoonnummer uit vrije tekst (bijv. naam).
String? extractPhoneNumberFromText(String? text) {
  if (text == null || text.isEmpty) return null;
  final match = _textPhoneRegex.firstMatch(text);
  if (match == null) return null;
  final digits = match.group(1)!.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 7 || digits.length > 15) return null;
  return '+$digits';
}

/// Zoekt het telefoonnummer van de gesprekspartner in een 1-op-1 bridge-chat.
String? extractBridgePhoneForRoom(Room room) {
  final directId = room.directChatMatrixID;
  final fromDirect = extractPhoneNumberFromMxid(directId);
  if (fromDirect != null) return fromDirect;

  final ownId = room.client.userID;
  for (final member in room.getParticipants()) {
    if (member.id == ownId) continue;
    if (isBridgeBot(member.id, room)) continue;
    final fromMember =
        extractPhoneNumberFromMxid(member.id) ??
        extractPhoneNumberFromText(member.displayName);
    if (fromMember != null) return fromMember;
  }

  return extractPhoneNumberFromText(room.name);
}

/// Bouwt de externe URI om de contactpersoon in de originele app te openen.
Uri buildBridgeCallUri(String bridgeType, String phone) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  switch (bridgeType) {
    case 'whatsapp':
      return Uri.parse('https://wa.me/$digits');
    case 'signal':
      return Uri.parse('https://signal.me/#p/+$digits');
    case 'telegram':
      return Uri.parse('https://t.me/+$digits');
    default:
      return Uri.parse('tel:+$digits');
  }
}

/// True als deze 1-op-1 bridge-chat een herkenbaar telefoonnummer heeft om via
/// de originele app of telefoon-app te bellen.
bool canCallInOriginalApp(Room room) {
  if (!room.isDirectChat) return false;
  final type = getBridgeType(room);
  if (type == null || type == 'matrix') return false;
  return extractBridgePhoneForRoom(room) != null;
}

/// Toont een keuzemenu om het bridge-contact te bellen via de originele app
/// (WhatsApp/Signal/Telegram) of rechtstreeks via de telefoon-app.
Future<void> showBridgeCallSheet(BuildContext context, Room room) async {
  final l10n = L10n.of(context);
  final bridgeType = getBridgeType(room) ?? '';
  final bridgeLabel = getBridgeTypeLabel(bridgeType);
  final phone = extractBridgePhoneForRoom(room);
  if (phone == null) return;

  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  final appUri = buildBridgeCallUri(bridgeType, phone);
  final telUri = Uri.parse('tel:+$digits');

  final chosenUri = await showModalBottomSheet<Uri>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (appUri.scheme != 'tel')
            ListTile(
              leading: Icon(
                getBridgeTypeIcon(bridgeType),
                color: getBridgeTypeColor(bridgeType),
              ),
              title: Text(l10n.callInOriginalApp(bridgeLabel)),
              subtitle: Text(phone),
              onTap: () => Navigator.of(sheetContext).pop(appUri),
            ),
          ListTile(
            leading: const Icon(Icons.phone_outlined),
            title: Text(l10n.callViaPhoneApp),
            subtitle: Text(phone),
            onTap: () => Navigator.of(sheetContext).pop(telUri),
          ),
        ],
      ),
    ),
  );

  if (chosenUri == null) return;
  await launchUrl(chosenUri, mode: LaunchMode.externalApplication);
}
