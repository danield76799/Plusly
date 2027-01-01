import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/bridge_utils.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/room_display_avatar.dart';

const _contactsChannel = MethodChannel('com.danield.plusly.app/contacts');

/// Probeert op Android rechtstreeks een WhatsApp-spraakoproep te starten via
/// het telefoonboek. Geeft false terug als dat niet lukt (bijv. nummer niet in
/// contacten), waarna de chat via `wa.me` wordt geopend.
Future<bool> tryStartWhatsAppVoiceCall(String phone) async {
  if (!PlatformInfos.isAndroid) return false;
  try {
    final started = await _contactsChannel.invokeMethod<bool>(
      'startWhatsAppCall',
      {'phone': phone},
    );
    return started == true;
  } catch (_) {
    return false;
  }
}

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
///
/// Slaat de eigen Matrix-gebruiker, bridge-bots en de eigen bridge-puppet
/// (herkend aan dezelfde avatar-URL of naam) over, en geeft voorrang aan de
/// deelnemer die exact bij de kamernaam past.
String? extractBridgePhoneForRoom(Room room) {
  final directId = room.directChatMatrixID;
  if (directId != null && !isBridgeBotAccount(directId)) {
    final fromDirect = extractPhoneNumberFromMxid(directId);
    if (fromDirect != null) return fromDirect;
  }

  final ownId = room.client.userID;
  final ownAvatarUrl = ownId != null
      ? room.getState(EventTypes.RoomMember, ownId)?.content['avatar_url']
            as String?
      : null;
  final ownDisplayName = ownId != null
      ? room.getState(EventTypes.RoomMember, ownId)?.content['displayname']
            as String?
      : null;
  final normOwnName = ownDisplayName != null
      ? normalizeAvatarMatchName(ownDisplayName)
      : '';

  final candidates = <User>[];
  for (final member in room.getParticipants()) {
    if (member.id == ownId) continue;
    if (isBridgeBotAccount(member.id)) continue;
    final memberAvatar =
        room.getState(EventTypes.RoomMember, member.id)?.content['avatar_url']
            as String?;
    if (ownAvatarUrl != null &&
        ownAvatarUrl.isNotEmpty &&
        memberAvatar == ownAvatarUrl) {
      continue;
    }
    final memberName = member.displayName;
    if (normOwnName.isNotEmpty &&
        memberName != null &&
        normalizeAvatarMatchName(memberName) == normOwnName) {
      continue;
    }
    candidates.add(member);
  }

  // 1. Exacte match met de kamernaam (werkt ook wanneer eigen puppet aanwezig is).
  if (room.name.isNotEmpty) {
    for (final member in candidates) {
      if (memberMatchesRoomName(
        roomName: room.name,
        userId: member.id,
        displayName: member.displayName,
      )) {
        final phone =
            extractPhoneNumberFromMxid(member.id) ??
            extractPhoneNumberFromText(member.displayName);
        if (phone != null) return phone;
      }
    }
  }

  // 2. Precies één andere menselijke deelnemer in de kamer.
  if (candidates.length == 1) {
    final partner = candidates.first;
    final phone =
        extractPhoneNumberFromMxid(partner.id) ??
        extractPhoneNumberFromText(partner.displayName);
    if (phone != null) return phone;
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
  final cached = _canCallCache[room.id];
  final now = DateTime.now();
  if (cached != null && now.difference(cached.$2) < _canCallTtl) {
    return cached.$1;
  }
  final value = _computeCanCallInOriginalApp(room);
  if (_canCallCache.length > 500) _canCallCache.clear();
  _canCallCache[room.id] = (value, now);
  return value;
}

const _canCallTtl = Duration(minutes: 2);
final _canCallCache = <String, (bool, DateTime)>{};

bool _computeCanCallInOriginalApp(Room room) {
  final memberCount =
      room.summary.mJoinedMemberCount ?? room.getParticipants().length;
  final looksLikeDm = room.isDirectChat || (memberCount > 0 && memberCount <= 4);
  if (!looksLikeDm) return false;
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
  if (bridgeType == 'whatsapp' && chosenUri == appUri) {
    final called = await tryStartWhatsAppVoiceCall(phone);
    if (called) return;
  }
  await launchUrl(chosenUri, mode: LaunchMode.externalApplication);
}
