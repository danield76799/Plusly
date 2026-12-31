import 'dart:async';
import 'dart:collection';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/utils/bridge_utils.dart';

final _bridgeNameSuffixRegex = RegExp(
  r'\s*\((WA|TG|Signal|Discord|Slack|Matrix|Telegram|WhatsApp|LinkedIn)\)\s*$',
  caseSensitive: false,
);
final _bridgeNamePrefixRegex = RegExp(
  r'^(Telegram|WhatsApp|Signal|Discord|Matrix|LinkedIn)\s+',
  caseSensitive: false,
);
final _nonDigitsRegex = RegExp(r'[^0-9]');

/// Normaliseert een kamer- of gebruikersnaam zodat bridge-tags zoals "(WA)"
/// een match tussen kamernaam en puppet-naam niet in de weg staan.
String normalizeAvatarMatchName(String raw) => raw
    .trim()
    .replaceAll(_bridgeNameSuffixRegex, '')
    .replaceAll(_bridgeNamePrefixRegex, '')
    .trim()
    .toLowerCase();

/// Haalt een telefoonnummer (7..15 cijfers) uit een kamernaam, of null.
String? extractAvatarMatchPhoneDigits(String raw) {
  var digits = raw.replaceAll(_nonDigitsRegex, '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.length < 7 || digits.length > 15) return null;
  return digits;
}

/// True wanneer [userId] / [displayName] aantoonbaar de gesprekspartner is van
/// een 1-op-1 chat met naam [roomName]. Voorkomt dat je eigen WhatsApp-puppet
/// of een willekeurig groepslid wordt gekozen.
bool memberMatchesRoomName({
  required String roomName,
  required String userId,
  String? displayName,
}) {
  final normRoom = normalizeAvatarMatchName(roomName);
  if (normRoom.isEmpty) return false;

  if (displayName != null && displayName.isNotEmpty) {
    final normUser = normalizeAvatarMatchName(displayName);
    if (normUser.isNotEmpty) {
      if (normUser == normRoom) return true;
      if (normUser.length >= 4 &&
          normRoom.length >= 4 &&
          (normUser.startsWith(normRoom) || normRoom.startsWith(normUser))) {
        return true;
      }
    }
  }

  final phoneDigits = extractAvatarMatchPhoneDigits(roomName);
  if (phoneDigits != null && userId.contains(phoneDigits)) {
    return true;
  }

  return false;
}

bool _isValidMxcUri(Uri? uri) =>
    uri != null &&
    uri.scheme == 'mxc' &&
    uri.host.isNotEmpty &&
    uri.pathSegments.isNotEmpty &&
    uri.pathSegments.first.isNotEmpty;

class _ProfileAvatarCacheEntry {
  const _ProfileAvatarCacheEntry(this.uri, this.fetchedAt);

  final Uri? uri;
  final DateTime fetchedAt;
}

const _profileAvatarCacheTtl = Duration(minutes: 15);
const _maxAvatarCacheEntries = 500;

final Map<String, _ProfileAvatarCacheEntry> _profileAvatarCache = {};
final Set<String> _loadedRoomKeys = {};

bool _hasFreshProfileAvatar(String userId) {
  final entry = _profileAvatarCache[userId];
  if (entry == null) return false;
  return DateTime.now().difference(entry.fetchedAt) < _profileAvatarCacheTtl;
}

void _storeProfileAvatar(String userId, Uri? uri) {
  if (_profileAvatarCache.length >= _maxAvatarCacheEntries) {
    _profileAvatarCache.clear();
  }
  _profileAvatarCache[userId] = _ProfileAvatarCacheEntry(uri, DateTime.now());
}

Uri? _avatarForUser(Room room, String userId, String? ownAvatarUrl) {
  final stateUrl =
      room.getState(EventTypes.RoomMember, userId)?.content['avatar_url']
          as String?;
  if (stateUrl != null && stateUrl.isNotEmpty && stateUrl != ownAvatarUrl) {
    final parsed = Uri.tryParse(stateUrl);
    if (_isValidMxcUri(parsed)) return parsed;
  }

  final cachedEntry = _profileAvatarCache[userId];
  final cachedProfile = cachedEntry?.uri;
  if (_isValidMxcUri(cachedProfile) &&
      cachedProfile.toString() != ownAvatarUrl) {
    return cachedProfile;
  }
  return null;
}

String? _displayNameForUser(Room room, String userId, User? user) {
  final stateName =
      room.getState(EventTypes.RoomMember, userId)?.content['displayname']
          as String?;
  if (stateName != null && stateName.isNotEmpty) return stateName;
  final name = user?.displayName;
  if (name != null && name.isNotEmpty) return name;
  return null;
}

String? _findExactDmPartnerId(Room room) {
  final directId = room.directChatMatrixID;
  final heroes = room.summary.mHeroes ?? const <String>[];
  final participants = room.getParticipants();
  if (directId == null && heroes.isEmpty && participants.isEmpty) {
    return null;
  }

  final ownId = room.client.userID;
  final ownAvatarUrl = ownId != null
      ? room.getState(EventTypes.RoomMember, ownId)?.content['avatar_url']
            as String?
      : null;
  final ownDisplayName = ownId != null
      ? _displayNameForUser(room, ownId, null)
      : null;
  final normOwnName = ownDisplayName != null
      ? normalizeAvatarMatchName(ownDisplayName)
      : '';

  final candidateUsers = <String, User?>{};

  void addCandidate(String id, [User? user]) {
    if (id.isEmpty || id == ownId) return;
    if (isBridgeBotAccount(id)) return;
    final stateUrl =
        room.getState(EventTypes.RoomMember, id)?.content['avatar_url']
            as String?;
    if (ownAvatarUrl != null &&
        ownAvatarUrl.isNotEmpty &&
        stateUrl == ownAvatarUrl) {
      return;
    }
    candidateUsers.putIfAbsent(id, () => user);
  }

  if (directId != null) addCandidate(directId);
  for (final heroId in heroes) {
    addCandidate(heroId);
  }
  // Alleen kleine kamers scannen (DM's / bridge-DM's), nooit grote groepen.
  if (participants.length <= 15) {
    for (final user in participants) {
      addCandidate(user.id, user);
    }
  }

  // 1. Exacte match tussen kamernaam en puppet-naam / telefoonnummer.
  //    Werkt ook bij bridge-DM's die niet in m.direct staan én wanneer zowel
  //    de eigen puppet als het contact in de kamer zitten.
  if (room.name.isNotEmpty) {
    for (final entry in candidateUsers.entries) {
      final displayName = _displayNameForUser(room, entry.key, entry.value);
      if (memberMatchesRoomName(
        roomName: room.name,
        userId: entry.key,
        displayName: displayName,
      )) {
        return entry.key;
      }
    }
  }

  // 2. Expliciete 1-op-1 DM via directChatMatrixID.
  if (room.isDirectChat &&
      directId != null &&
      candidateUsers.containsKey(directId)) {
    return directId;
  }

  // 3. Volledig geladen kleine 1-op-1 bridge-DM met precies één andere
  //    menselijke deelnemer (ook als kamernaam afwijkt van de WhatsApp-naam).
  final roomKey = '${room.client.userID}/${room.id}';
  final joinedCount = room.summary.mJoinedMemberCount;
  final membersTrusted =
      room.participantListComplete ||
      _loadedRoomKeys.contains(roomKey) ||
      (joinedCount != null && joinedCount <= 3);
  if (membersTrusted && participants.length <= 15) {
    final otherHumans = <String>[];
    for (final user in participants) {
      if (user.id == ownId) continue;
      if (isBridgeBotAccount(user.id)) continue;
      final stateUrl =
          room.getState(EventTypes.RoomMember, user.id)?.content['avatar_url']
              as String?;
      if (ownAvatarUrl != null &&
          ownAvatarUrl.isNotEmpty &&
          stateUrl == ownAvatarUrl) {
        continue;
      }
      final memberName = _displayNameForUser(room, user.id, user);
      final normMemberName = memberName != null
          ? normalizeAvatarMatchName(memberName)
          : '';
      if (normOwnName.isNotEmpty &&
          normMemberName.isNotEmpty &&
          normMemberName == normOwnName) {
        continue;
      }
      otherHumans.add(user.id);
    }
    if (otherHumans.length == 1) {
      return otherHumans.first;
    }
  }

  // 4. Naamloze 1-op-1 DM met precies één andere (niet-bot) hero.
  if (room.name.isEmpty) {
    final validHeroes = heroes
        .where((id) => id.isNotEmpty && id != ownId && !isBridgeBotAccount(id))
        .toList();
    if (validHeroes.length == 1) {
      return validHeroes.first;
    }
  }

  return null;
}

/// De avatar die een kamer in de chatlijst hoort te tonen.
///
/// De kamer-avatar (`m.room.avatar`) heeft voorrang. Voor 1-op-1 DM's (ook
/// bridge-DM's zonder `m.direct`) valt deze helper terug op de exacte
/// gesprekspartner (op basis van kamernaam/telefoonnummer, `directChatMatrixID`,
/// volledig geladen 1-op-1 deelnemers of `summary.mHeroes`), inclusief
/// gecachete globale profiel-avatars. Eigen gebruiker, bridge-bots, de eigen
/// bridge-puppet en willekeurige groepsleden worden nooit gebruikt.
Uri? roomDisplayAvatar(Room room) {
  // 1. Kamer-avatar (`m.room.avatar`), inclusief de DM-partner-fallback van de SDK.
  final avatar = room.avatar;
  if (_isValidMxcUri(avatar)) return avatar;

  final partnerId = _findExactDmPartnerId(room);
  if (partnerId == null) return null;

  final ownId = room.client.userID;
  final ownAvatarUrl = ownId != null
      ? room.getState(EventTypes.RoomMember, ownId)?.content['avatar_url']
            as String?
      : null;

  return _avatarForUser(room, partnerId, ownAvatarUrl);
}

const _maxConcurrentAvatarLoads = 4;
int _activeAvatarLoads = 0;
final Queue<Completer<void>> _avatarLoadWaiters = Queue<Completer<void>>();

Future<T> _runWithAvatarLoadSlot<T>(Future<T> Function() action) async {
  while (_activeAvatarLoads >= _maxConcurrentAvatarLoads) {
    final waiter = Completer<void>();
    _avatarLoadWaiters.add(waiter);
    await waiter.future;
  }
  _activeAvatarLoads++;
  try {
    return await action();
  } finally {
    _activeAvatarLoads--;
    if (_avatarLoadWaiters.isNotEmpty) {
      _avatarLoadWaiters.removeFirst().complete();
    }
  }
}

/// Laadt de gegevens die [roomDisplayAvatar] nodig heeft.
///
/// Bridge-kamers hebben door `lazyLoadMembers: true` soms de `m.room.avatar`
/// of puppet-`m.room.member` nog niet in het geheugen, of de profielfoto staat
/// alleen op het globale Matrix-profiel van de puppet.
final Map<String, Future<void>> _avatarLoads = {};

Future<void> ensureRoomAvatarData(Room room) {
  if (room.name.isNotEmpty && roomDisplayAvatar(room) != null) {
    return Future.value();
  }
  final key = '${room.client.userID}/${room.id}';
  if (_avatarLoads.length >= _maxAvatarCacheEntries &&
      !_avatarLoads.containsKey(key)) {
    _avatarLoads.clear();
  }
  if (_loadedRoomKeys.length >= _maxAvatarCacheEntries) {
    _loadedRoomKeys.clear();
  }
  return _avatarLoads[key] ??= _runWithAvatarLoadSlot(
    () => _loadRoomAvatarData(room, key),
  );
}

Future<void> _loadRoomAvatarData(Room room, String key) async {
  var hadTransientError = false;
  final memberCount =
      room.summary.mJoinedMemberCount ?? room.getParticipants().length;

  // 1. Sommige (vooral bridge- en groeps-)kamers missen de m.room.avatar-state
  //    in de lokale lazy-load-state. Voor grote groepen (> 15 leden) halen we
  //    alléén het enkele m.room.avatar-event op i.p.v. honderden member-events.
  if (room.getState(EventTypes.RoomAvatar) == null) {
    if (memberCount > 15) {
      try {
        final content = await room.client.getRoomStateWithKey(
          room.id,
          EventTypes.RoomAvatar,
          '',
        );
        room.setState(
          StrippedStateEvent(
            type: EventTypes.RoomAvatar,
            stateKey: '',
            senderId: '',
            content: content,
          ),
        );
      } catch (_) {
        // 404 (M_NOT_FOUND) is normaal wanneer de groep geen groepsfoto heeft.
      }
      return;
    }

    try {
      final states = await room.client.getRoomState(room.id);
      for (final state in states) {
        room.setState(state);
      }
      _loadedRoomKeys.add(key);
    } catch (e, s) {
      hadTransientError = true;
      Logs().w('Room state voor avatar laden mislukt', e, s);
    }
    if (roomDisplayAvatar(room) != null) return;
  }

  // 2. Hero-users laden (Matrix-DM's en naamloze chats).
  try {
    await room.loadHeroUsers();
  } catch (_) {}
  if (roomDisplayAvatar(room) != null) return;

  // 3. Kleine kamers / bridge-DM's: deelnemers ophalen mét `cache: true`
  //    omdat unencrypted bridge-kamers ze anders niet in room.states bewaren.
  if (memberCount <= 15 && !_loadedRoomKeys.contains(key)) {
    try {
      final users = await room.requestParticipants(
        const [Membership.join, Membership.invite, Membership.knock],
        true,
        true,
      );
      for (final user in users) {
        if (room.getState(EventTypes.RoomMember, user.id) == null) {
          room.setState(user);
        }
      }
      _loadedRoomKeys.add(key);
    } catch (e, s) {
      hadTransientError = true;
      Logs().d('Deelnemers voor avatar laden mislukt', e, s);
    }
    if (roomDisplayAvatar(room) != null) return;
  }

  // 4. Als we de exacte DM-partner herkennen maar die geen avatar in
  //    m.room.member heeft, haal dan éénmaal (per TTL) zijn globale profiel op.
  final partnerId = _findExactDmPartnerId(room);
  if (partnerId != null && !_hasFreshProfileAvatar(partnerId)) {
    try {
      final profile = await room.client.getUserProfile(partnerId);
      _storeProfileAvatar(partnerId, profile.avatarUrl);
    } catch (e, s) {
      hadTransientError = true;
      Logs().d('Profiel-avatar ophalen mislukt voor $partnerId', e, s);
    }
  }

  // Bij een tijdelijke netwerk-/rate-limit-fout opnieuw laten proberen bij een
  // volgende scroll/rebuild in plaats van blijvend op een letter te blijven.
  if (hadTransientError && roomDisplayAvatar(room) == null) {
    _avatarLoads.remove(key);
  }
}
