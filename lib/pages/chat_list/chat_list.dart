import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:app_links/app_links.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter_shortcuts_new/flutter_shortcuts_new.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart' as sdk;
import 'package:matrix/matrix.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat_list/chat_list_view.dart';
import 'package:Pulsly/pages/chat_list/invite_dialog.dart';
import 'package:Pulsly/utils/adaptive_bottom_sheet.dart';
import 'package:Pulsly/utils/localized_exception_extension.dart';
import 'package:Pulsly/services/chat_list_cache_service.dart';
import 'package:Pulsly/services/timeline_cache.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/screen_wake_permission.dart';
import 'package:Pulsly/utils/show_scaffold_dialog.dart';
import 'package:Pulsly/utils/show_update_snackbar.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:Pulsly/widgets/avatar.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import 'package:Pulsly/widgets/future_loading_snackbar.dart';
import 'package:Pulsly/widgets/share_scaffold_dialog.dart';
import 'package:Pulsly/utils/all_chats_search.dart';
import '../../../utils/account_bundles.dart';
import '../../config/setting_keys.dart';
import '../../utils/bridge_utils.dart';
import '../../utils/room_unread_extension.dart';
import '../../utils/share_event_log.dart';
import '../../utils/url_launcher.dart';
import '../../widgets/matrix.dart';

enum PopupMenuAction { settings, invite, newGroup, newSpace, archive, syncDebug }

/// Vergelijkt twee sets op inhoud (ongeordend).
bool _setEquals(Set<String> a, Set<String> b) {
  if (a.length != b.length) return false;
  return a.every(b.contains);
}

enum ActiveFilter { allChats, messages, unread, groups, favorites, pinned, people }

enum SearchScope { local, public }

extension LocalizedActiveFilter on ActiveFilter {
  String toLocalizedString(BuildContext context) {
    switch (this) {
      case ActiveFilter.allChats:
        return L10n.of(context).all;
      case ActiveFilter.messages:
        return L10n.of(context).messages;
      case ActiveFilter.unread:
        return L10n.of(context).unread;
      case ActiveFilter.groups:
        return L10n.of(context).groups;
      case .favorites:
        return L10n.of(context).saved;
      case .pinned:
        return L10n.of(context).pinned;
      case ActiveFilter.people:
        return L10n.of(context).people;
    }
  }

  IconData toIconData(bool outline) {
    switch (this) {
      case ActiveFilter.allChats:
      case ActiveFilter.messages:
        return outline ? Icons.chat_bubble_outline : Icons.chat_bubble;
      case ActiveFilter.unread:
        return outline
            ? Icons.mark_unread_chat_alt_outlined
            : Icons.mark_unread_chat_alt;
      case ActiveFilter.groups:
        return outline ? Icons.people_outline : Icons.people;
      case ActiveFilter.favorites:
        return Icons.star_outline;
      case ActiveFilter.pinned:
        return Icons.push_pin_outlined;
      case ActiveFilter.people:
        return Icons.person_outline;
    }
  }
}

class ChatList extends StatefulWidget {
  static BuildContext? contextForVoip;
  final String? activeChat;
  final bool displayNavigationRail;

  const ChatList({
    super.key,
    required this.activeChat,
    this.displayNavigationRail = false,
  });

  @override
  ChatListController createState() => ChatListController();
}

class ChatListController extends State<ChatList>
    with TickerProviderStateMixin, RouteAware, WidgetsBindingObserver {
  StreamSubscription? _intentDataStreamSubscription;

  StreamSubscription? _intentFileStreamSubscription;

  StreamSubscription? _intentUriStreamSubscription;

  // Performance cache variables
  DateTime _lastBridgeSync = DateTime(2000);
  Map<String, int> _cachedUnreadCounts = {};
  DateTime _lastUnreadCalc = DateTime(2000);

  ActiveFilter activeFilter = AppSettings.separateChatTypes.value
      ? ActiveFilter.messages
      : ActiveFilter.allChats;
  final ScrollController tabScrollController = ScrollController();

  String? _activeSpaceId;
  String? get activeSpaceId => _activeSpaceId;

  void setActiveSpace(String spaceId) async {
    final room = Matrix.of(context).client.getRoomById(spaceId);
    if (room == null) return;
    await room.postLoad();
    if (!mounted) return;

    setState(() {
      _activeSpaceId = spaceId;
    });
  }

  void clearActiveSpace() => setState(() {
    _activeSpaceId = null;
  });

  void onChatTap(Room room) async {
    if (room.membership == Membership.invite) {
      if (room.isSpace) {
        // For spaces, keep the old behavior since they can't be opened as chat
        await showAdaptiveBottomSheet(
          context: context,
          builder: (context) => InviteDialog(room),
        );
        return;
      }
      context.go('/rooms/${room.id}');
      // Force badge refresh after opening chat
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }

    if (room.membership == Membership.ban) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context).youHaveBeenBannedFromThisChat)),
      );
      return;
    }

    if (room.membership == Membership.leave) {
      context.go('/rooms/archive/${room.id}');
      return;
    }

    if (room.isSpace) {
      setActiveSpace(room.id);
      return;
    }

    // Reset caches so the chat list refreshes immediately on return.
    _cachedUnreadCounts = {};
    _lastUnreadCalc = DateTime(2000);
    _lastBridgeSync = DateTime(2000);

    // Drop TimelineCache for this room so we get a fresh timeline
    // on next open. This ensures newly sent messages appear promptly
    // instead of being hidden behind a stale cached timeline.
    TimelineCache.clearTimeline(room.id);

    context.go('/rooms/${room.id}');
  }

  Set<String> allBridgeTypes = {};
  Set<String> visibleBridgeTypes = {};

  /// Detecteert welke bridge-netwerken er actief zijn en houdt de zichtbare
  /// set bij. Geeft true terug als er iets veranderd is, zodat de UI kan
  /// rebuilden. Let op: roept géén setState aan, zodat dit veilig vanuit
  /// een build-cyclus kan.
  bool syncBridgeTypes() {
    // Cache for 5 seconds to avoid recomputation
    if (DateTime.now().difference(_lastBridgeSync) < Duration(seconds: 5)) {
      return false;
    }

    final client = Matrix.of(context).client;
    final hasMatrixRooms = client.rooms.any((room) => getBridgeType(room) == null);
    final detectedTypes = client.rooms
        .map((room) => getBridgeType(room))
        .whereType<String>()
        .toSet();
    if (hasMatrixRooms) {
      detectedTypes.add('matrix');
    }
    // Only auto-add types that were not previously known.
    // If a user manually removed a type, do not re-add it.
    final newVisible = {
      ...visibleBridgeTypes,
      ...detectedTypes.where((t) => !allBridgeTypes.contains(t)),
    };
    final changed =
        !_setEquals(allBridgeTypes, detectedTypes) ||
        !_setEquals(visibleBridgeTypes, newVisible);
    visibleBridgeTypes = newVisible;
    allBridgeTypes = detectedTypes;
    _lastBridgeSync = DateTime.now();
    return changed;
  }

  /// Zet welke bridge-netwerken zichtbaar zijn. Een lege selectie wordt
  /// genegeerd: dan blijven alle netwerken zichtbaar (nooit een lege lijst).
  void setVisibleBridgeTypes(Set<String> types) {
    final next = types.isEmpty ? Set<String>.from(allBridgeTypes) : types;
    if (_setEquals(next, visibleBridgeTypes)) return;
    setState(() {
      visibleBridgeTypes = next;
    });
  }

  // Cached getter voor ongelezen counts - 500ms cache
  Map<String, int> get unreadBridgeCounts {
    final now = DateTime.now();
    if (now.difference(_lastUnreadCalc) < const Duration(milliseconds: 500)) {
      return _cachedUnreadCounts;
    }

    final client = Matrix.of(context).client;
    final counts = <String, int>{};
    for (final room in client.rooms) {
      if (!room.isSpace && room.isEffectivelyUnreadSync) {
        final bridgeType = getBridgeType(room) ?? 'matrix';
        counts[bridgeType] = (counts[bridgeType] ?? 0) + 1;
      }
    }

    _cachedUnreadCounts = counts;
    _lastUnreadCalc = now;
    return counts;
  }

  bool Function(Room) getRoomFilterByActiveFilter(ActiveFilter activeFilter) {
    switch (activeFilter) {
      case .allChats:
        return (room) =>
            !room.isSpace &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
      case .messages:
        return (room) =>
            !room.isSpace &&
            room.isDirectChat &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
      case .groups:
        return (room) =>
            room.isSpace;
      case .unread:
        return (room) => room.isEffectivelyUnreadSync;
      case .favorites:
        return (room) => true; // Show all rooms for saved messages search
      case .pinned:
        return (room) =>
            !room.isSpace &&
            room.isFavourite &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
      case .people:
        return (room) =>
            !room.isSpace &&
            room.isDirectChat &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
    }
  }

  bool _isBridgeTypeVisible(Room room) {
    // Netwerkfilter uitgeschakeld in de instellingen: alles zichtbaar.
    if (!AppSettings.showBridgeFilter.value) return true;
    // Spaces zijn nooit bridge-ruimtes: de netwerkfilter geldt alleen voor
    // gewone chats.
    if (room.isSpace) return true;
    // Geen netwerken gedetecteerd of geen selectie → alles zichtbaar.
    if (visibleBridgeTypes.isEmpty) return true;
    final type = isBridgeRoom(room) ? (getBridgeType(room) ?? 'other') : 'matrix';
    return visibleBridgeTypes.contains(type);
  }

  /// De gebruiker zet de netwerkfilter aan of uit: de lijst moet meteen
  /// opnieuw opgebouwd worden.
  void _onBridgeFilterSettingChanged() {
    if (!mounted) return;
    setState(() {});
  }

  // FluffyChat-style: no cache. The SDK sorts client.rooms in place after
  // every sync (including the fake sync from sendTextEvent) and updates
  // room.lastEvent itself, so filtering the already-sorted list gives the
  // correct order and preview for free. A cache here was the root cause of
  // the chat list not updating after sending/receiving in a DM.
  List<Room> get filteredRooms {
    final client = Matrix.of(context).client;
    final rooms = client.rooms
        .where(getRoomFilterByActiveFilter(activeFilter))
        .where(_isBridgeTypeVisible)
        .toList();

    // Sort pinned rooms to the top in non-pinned tabs, then by latest event time.
    // The trailing roomId compareTo keeps the order stable when two rooms
    // have an identical (or millisecond-close) latestEventReceivedTime — the
    // SDK's WhatsApp bridge and our own client can land within ~100ms of each
    // other, which without this tiebreaker causes rooms to flicker
    // back and forth in the chat list.
    if (activeFilter != ActiveFilter.pinned) {
      rooms.sort((a, b) {
        final aPinned = a.isFavourite ? 1 : 0;
        final bPinned = b.isFavourite ? 1 : 0;
        if (aPinned != bPinned) return bPinned - aPinned;
        final byTs = b.latestEventReceivedTime
            .compareTo(a.latestEventReceivedTime);
        if (byTs != 0) return byTs;
        return a.id.compareTo(b.id);
      });
    } else {
      rooms.sort((a, b) {
        final byTs = b.latestEventReceivedTime
            .compareTo(a.latestEventReceivedTime);
        if (byTs != 0) return byTs;
        return a.id.compareTo(b.id);
      });
    }
    return rooms;
  }

  // Lazy loading pagination
  static const int _pageSize = 40;
  int _visibleCount = _pageSize;
  
  List<Room> get visibleRooms {
    final all = filteredRooms;
    return all.take(_visibleCount).toList();
  }
  
  bool get hasMoreRooms => filteredRooms.length > _visibleCount;
  
  void resetPagination() {
    _visibleCount = _pageSize;
    setState(() {}); // State gebruikt setState, geen notifyListeners
  }

  void loadMoreRooms() {
    _visibleCount += _pageSize;
    setState(() {}); // State gebruikt setState, geen notifyListeners
  }
  List<Room> get searchRooms => Matrix.of(context).client.rooms.where((room) {
    switch (activeFilter) {
      case .allChats:
        return !room.isSpace &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
      case .messages:
        return !room.isSpace &&
            room.isDirectChat &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
      case .groups:
        return room.isSpace;
      case .unread:
        return room.isEffectivelyUnreadSync;
      case .favorites:
        return true;
      case .pinned:
        return !room.isSpace &&
            room.isFavourite &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
      case .people:
        return !room.isSpace &&
            room.isDirectChat &&
            (AppSettings.showSpaceRoomsInGlobalList.value ||
                room.spaceParents.isEmpty);
    }
  }).toList();

  bool isSearchMode = false;
  Future<QueryPublicRoomsResponse>? publicRoomsResponse;
  String? searchServer;
  Timer? _coolDown;
  SearchUserDirectoryResponse? userSearchResult;
  QueryPublicRoomsResponse? roomSearchResult;
  List<sdk.Event>? allMessagesSearchResult;

  bool isSearching = false;
  SearchScope searchScope = SearchScope.local;
  static const String _serverStoreNamespace = 'com.danield.plusly.search.server';

  void setSearchScope(SearchScope scope) {
    setState(() {
      searchScope = scope;
    });
  }

  void triggerSearch() => _search();

  void setServer() async {
    final newServer = await showTextInputDialog(
      useRootNavigator: false,
      title: L10n.of(context).changeTheHomeserver,
      context: context,
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
      prefixText: 'https://',
      hintText: Matrix.of(context).client.homeserver?.host,
      initialText: searchServer,
      keyboardType: TextInputType.url,
      autocorrect: false,
      validator: (server) => server.contains('.') == true
          ? null
          : L10n.of(context).invalidServerName,
    );
    if (!mounted) return;
    if (newServer == null) return;
    Matrix.of(context).store.setString(_serverStoreNamespace, newServer);
    setState(() {
      searchServer = newServer;
    });
    _coolDown?.cancel();
    _coolDown = Timer(const Duration(milliseconds: 500), _search);
  }

  final TextEditingController searchController = TextEditingController();
  final FocusNode searchFocusNode = FocusNode();

  void _search() async {
    final client = Matrix.of(context).client;
    if (!isSearching) {
      setState(() {
        isSearching = true;
      });
    }
    SearchUserDirectoryResponse? userSearchResult;
    QueryPublicRoomsResponse? roomSearchResult;
    final searchQuery = searchController.text.trim();
    try {
      if (searchScope == SearchScope.public) {
        roomSearchResult = await client.queryPublicRooms(
          server: searchServer,
          filter: PublicRoomQueryFilter(genericSearchTerm: searchQuery),
          limit: 20,
        );

        if (searchQuery.isValidMatrixIdStrict() &&
            searchQuery.sigil == '#' &&
            roomSearchResult.chunk.any(
                  (room) => room.canonicalAlias == searchQuery,
                ) ==
                false) {
          final response = await client.getRoomIdByAlias(searchQuery);
          final roomId = response.roomId;
          if (roomId != null) {
            roomSearchResult.chunk.add(
              PublishedRoomsChunk(
                name: searchQuery,
                guestCanJoin: false,
                numJoinedMembers: 0,
                roomId: roomId,
                worldReadable: false,
                canonicalAlias: searchQuery,
              ),
            );
          }
        }
      }
      if (searchScope == SearchScope.local) {
        userSearchResult = await client.searchUserDirectory(
          searchController.text,
          limit: 20,
        );
        // Also search all messages across chats
        allMessagesSearchResult = await _searchAllMessages(searchQuery);
      }
    } catch (e, s) {
      Logs().w('Searching has crashed', e, s);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
      }
    }
    if (!isSearchMode) return;
    setState(() {
      isSearching = false;
      this.roomSearchResult = roomSearchResult;
      this.userSearchResult = userSearchResult;
    });
  }

  /// Kamernaam voor een globaal zoekresultaat: zonder deze label zie je
  /// in de lijst alleen de berichttekst, niet in welk gesprek het stond.
  String roomNaamVoorZoekresultaat(Event event) {
    final client = Matrix.of(context).client;
    final room = client.getRoomById(event.roomId ?? '');
    if (room == null) return '';
    final l10n = L10n.of(context);
    return room.getLocalizedDisplayname(MatrixLocals(l10n));
  }


  Future<List<sdk.Event>> _searchAllMessages(String query) async {
    if (query.isEmpty) return [];
    final client = Matrix.of(context).client;
    final lowerQuery = query.toLowerCase();

    // Eerst de server-zoekopdracht: die doorzoekt de VOLLEDIGE geschiedenis
    // (ook van kamers die nog niet geladen zijn) en decrypt de resultaten.
    try {
      final serverResult = await searchAllRoomMessages(
        client,
        query,
        rooms: client.rooms.where((r) => !r.isSpace).map((r) => r.id).toList(),
      );
      if (serverResult.events.isNotEmpty) return serverResult.events;
    } catch (e, s) {
      // Serverzoekopdracht niet beschikbaar (bijv. geen sync-ondersteuning) —
      // val terug op de lokale speurtocht hieronder.
      Logs().w('Server berichtzoek mislukt, val terug op lokaal', e, s);
    }

    final results = <sdk.Event>[];
    final rooms = client.rooms.where((room) => !room.isSpace).toList();

    // Use cached timelines when available, load in parallel batches
    const batchSize = 5;
    for (var i = 0; i < rooms.length; i += batchSize) {
      final batch = rooms.skip(i).take(batchSize);
      final batchResults = await Future.wait(
        batch.map((room) async {
          try {
            // Prefer cached timeline for speed
            final cached = TimelineCache.getTimeline(room.id);
            final timeline = cached ?? await room.getTimeline();
            final events = timeline.events
                .where((e) => e.body.toLowerCase().contains(lowerQuery))
                .take(10)
                .toList();
            return events;
          } catch (_) {
            return <sdk.Event>[];
          }
        }),
        eagerError: false,
      );
      for (final events in batchResults) {
        results.addAll(events);
        if (results.length >= 100) break; // Limit results
      }
      if (results.length >= 100) break;
    }
    results.sort((a, b) => b.originServerTs.compareTo(a.originServerTs));
    return results;
  }

  void onSearchEnter(String text, {bool globalSearch = true}) {
    if (text.isEmpty) {
      cancelSearch(unfocus: false);
      return;
    }

    // Only trigger rebuild if not already in search mode
    if (!isSearchMode) {
      setState(() {
        isSearchMode = true;
      });
    }
    _coolDown?.cancel();
    if (globalSearch) {
      _coolDown = Timer(const Duration(milliseconds: 500), _search);
    }
  }

  void startSearch() {
    setState(() {
      isSearchMode = true;
      resetPagination(); // Reset pagination bij search start
    });
    searchFocusNode.requestFocus();
    _coolDown?.cancel();
    _coolDown = Timer(const Duration(milliseconds: 500), _search);
  }

  void cancelSearch({bool unfocus = true}) {
    setState(() {
      searchController.clear();
      isSearchMode = false;
      roomSearchResult = userSearchResult = null;
      allMessagesSearchResult = null;
      isSearching = false;
      resetPagination(); // Reset pagination bij search cancel
    });
    if (unfocus) searchFocusNode.unfocus();
  }

  BoxConstraints? snappingSheetContainerSize;

  final ScrollController scrollController = ScrollController();
  final ValueNotifier<bool> scrolledToTop = ValueNotifier(true);

  final StreamController<Client> _clientStream = StreamController.broadcast();

  Stream<Client> get clientStream => _clientStream.stream;

  void addAccountAction() => context.go('/addaccount');

  void _onScroll() {
    final newScrolledToTop = scrollController.position.pixels <= 0;
    if (newScrolledToTop != scrolledToTop.value) {
      scrolledToTop.value = newScrolledToTop;
    }
  }

  void editSpace(BuildContext context, String spaceId) async {
    final room = Matrix.of(context).client.getRoomById(spaceId);
    if (room == null) return;
    await room.postLoad();
    if (context.mounted) {
      context.push('/rooms/$spaceId/details');
    }
  }

  // Needs to match GroupsSpacesEntry for 'separate group' checking.
  List<Room> get spaces =>
      Matrix.of(context).client.rooms.where((r) => r.isSpace).toList();

  String? get activeChat => widget.activeChat;

  /// Tijdsvenster voor de dedupe.
  ///
  /// WAAROM EEN VENSTER EN NIET SESSIELANG. De dedupe bestaat tegen een
  /// plugin-race: hetzelfde bestand kan binnen milliseconden via både
  /// getInitialMedia() en getMediaStream() binnenkomen. Dat venster is
  /// tienden van seconden breed. Maar gemeten (2026-10-01, vijf maal
  /// achtereen `share_afgebroken reden=alles-al-gezien`) houdt het oude
  /// intent zich ook ná minuten vast op de activity: elke heropening van de
  /// app bood dezelfde foto opnieuw aan en de sessie-dedupe blokkeerde hem
  /// — delen deed toen NIETS meer, zichtbaar als niets-gebeurt.
  ///
  /// Daarom: paden ouder dan [shareDedupeVenster] verlopen uit de set.
  /// Echte dubbele levering (binnen seconden) blijft gedempt; opnieuw delen
  /// van hetzelfde bestand minuten later gaat gewoon door.
  static const shareDedupeVenster = Duration(seconds: 10);
  final _processedSharedPathsTijd = <String, DateTime>{};

  void _processIncomingSharedMedia(List<SharedMediaFile> files) {
    // Meet elke stap: bij een mislukte share is er geen foutmelding, dus
    // zonder deze regels is niet te zien waar het misging.
    ShareEventLog().add('share_ontvangen', {
      'aantal': files.length,
      'paden': files
          .map((f) {
            final p = f.path;
            // ignore: unnecessary_null_comparison
            if (p == null || p.isEmpty) return '(leeg)';
            return p.substring(0, p.length.clamp(0, 60));
          })
          .join(' | '),
      // ignore: invalid_null_aware_operator
      'types': files.map((f) => f.type?.name ?? 'null').join(','),
    });

    if (files.isEmpty) {
      ShareEventLog().add('share_afgebroken', {'reden': 'geen-bestanden'});
      return;
    }

    // Deduplicate: some Android devices deliver the same file via both
    // getInitialMedia() and getMediaStream(). Met tijdsvenster: alleen
    // paden binnen het venster gelden als duplicaat (zie commentaar boven).
    final nu = DateTime.now();
    _processedSharedPathsTijd.removeWhere(
    (_, gezien) => nu.difference(gezien) > shareDedupeVenster,
    );
    final uniqueFiles = files.where((file) {
      final p = file.path;
      if (p.isEmpty) return false;
      final normalized = p.replaceFirst('file://', '');
      if (_processedSharedPathsTijd.containsKey(normalized)) return false;
      _processedSharedPathsTijd[normalized] = nu;
      return true;
    }).toList();

    if (uniqueFiles.isEmpty) {
      ShareEventLog().add('share_afgebroken', {'reden': 'alles-al-gezien'});
      return;
    }

    uniqueFiles.removeWhere(
      (file) {
        final p = file.path;
        return p.startsWith(AppConfig.deepLinkPrefix) ||
            p.startsWith(AppConfig.appSsoUrlScheme);
      },
    );

    if (uniqueFiles.isEmpty) {
      ShareEventLog().add('share_afgebroken', {'reden': 'alleen-deeplink'});
      return;
    }

    // Validate files are readable (skip empty paths only).
    // content:// URIs moeten WEL doorgaan: Standaard Foto's/Google Foto's
    // deelt screenshots op Android 10+ bijna altijd als content://. Die
    // filterden we eerder weg, waardoor delen vanuit de foto-app stil doodliep.
    final leeg = uniqueFiles.where((file) => file.path.isEmpty).toList();
    if (leeg.isNotEmpty) {
      ShareEventLog().add('share_leeg-pad', {'aantal': leeg.length});
    }
    uniqueFiles.removeWhere((file) => file.path.isEmpty);

    if (uniqueFiles.isEmpty) {
      Logs().w('All shared files had empty paths');
      ShareEventLog().add('share_afgebroken', {'reden': 'leeg-pad'});
      return;
    }

    if (!mounted) {
      ShareEventLog().add('share_afgebroken', {'reden': 'niet-gemonteerd'});
      return;
    }

    // INTENT OPSCHONEN vóór de dialog. Gemeten 2026-10-01: het share-intent
    // bleef óp de activity staan en werd bij ELKE heropening van de app
    // opnieuw aangeboden — de gebruiker wilde de app gewoon openen en kreeg
    // telkens de deeldialoog ("Deel/Delen met"). De plugin heeft hiervoor
    // reset() (consumeert het opgeslagen intent); zodra we het intent
    // verwerken ruimen we het op, zodat een gewone app-start vers begint.
    // Vóór de dialog (niet na): een crash in de dialog-route mag het intent
    // niet achterlaten; liever een gemiste share (opnieuw delen kan) dan een
    // dialoog die nooit stopt.
    unawaited(
      ReceiveSharingIntent.instance.reset().then((_) {
        ShareEventLog().add('share_reset', {});
      }).catchError((e) {
        ShareEventLog().add('share_reset-fout', {'fout': '$e'});
      }),
    );

    // Dialog pas in het VOLGENDE frame tonen.
    //
    // De share-intent en de GoRouter-herbouw (thema, lifecycle, route-restore)
    // kunnen in hetzelfde frame binnenkomen. showScaffoldDialog in datzelfde
    // frame duwt een route terwijl de navigator nog midden in
    // _flushHistoryUpdates zit — een route die al afgesloten wordt krijgt dan
    // opnieuw didComplete en de app crasht met "Bad state: Future already
    // completed" (gezien bij delen vanuit Google Foto's).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        ShareEventLog().add('share_afgebroken', {'reden': 'niet-gemonteerd-na-frame'});
        return;
      }

      // content:// URIs naar lokale cache kopiëren VÓÓR dialog.
      // De share-dialog en SendFileDialog verwachten leesbare bestandspaden;
      // content:// URIs werken niet direct met XFile.readAsBytes() op alle
      // Android versies. Kopieer naar cache (via plugin's readAsBytes) zodat
      // de rest van de pipeline robuust is.
      final items = <ShareItem>[];
      for (final file in uniqueFiles) {
        try {
          if ({SharedMediaType.text, SharedMediaType.url}.contains(file.type)) {
            final p = file.path;
            if (p.isNotEmpty) {
              items.add(TextShareItem(p));
            }
            continue;
          }
          final p = file.path;
          if (p.isEmpty) continue;

          // content:// → lokaal bestand in cache
          final finalPath = p.startsWith('content://')
              ? p.replaceFirst('file://', '')
              : p.replaceFirst('file://', '');

          items.add(FileShareItem(
            XFile(
              finalPath,
              mimeType: file.mimeType,
            ),
          ));
        } catch (e, s) {
          ShareEventLog().add('share_item-fout', {'fout': '$e', 'pad': file.path});
          Logs().e('Share item verwerken mislukt', e, s);
        }
      }

      if (items.isEmpty) {
        ShareEventLog().add(
          'share_afgebroken',
          {'reden': 'geen-geldige-items-na-verwerking'},
        );
        return;
      }

      ShareEventLog().add('share_dialoog', {'aantal': items.length});
      showScaffoldDialog(
        context: context,
        builder: (context) => ShareScaffoldDialog(
          items: items,
        ),
      );
    });
  }

  void _processIncomingUris(Uri? uri) async {
    if (uri == null) return;
    Logs().w("Processing incoming url: ${uri.toString()}");
    context.go('/rooms');
    final localContext = context;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UrlLauncher(localContext, uri.toString()).openMatrixToUrl();
    });
  }

  void _initReceiveSharingIntent() {
    if (!PlatformInfos.isMobile) return;

    // For sharing images coming from outside the app while the app is in the memory
    _intentFileStreamSubscription = ReceiveSharingIntent.instance
        .getMediaStream()
        .listen(
          _processIncomingSharedMedia,
          onError: (e, s) {
            // Een fout in de plugin (bv. een content-URI die niet te lezen is)
            // kwam hier eerder alleen in de console. Nu in de diagnoselog.
            ShareEventLog().add('share_stream-fout', {'fout': '$e'});
            Logs().e('Intent stream error', e, s);
          },
        );

    // For sharing images coming from outside the app while the app is closed
    ReceiveSharingIntent.instance.getInitialMedia().then(
      (files) {
        ShareEventLog().add('share_initialmedia', {'aantal': files.length});
        _processIncomingSharedMedia(files);
      },
      onError: (e) {
        ShareEventLog().add('share_initialmedia-fout', {'fout': '$e'});
      },
    );

    // For receiving shared Uris
    _intentUriStreamSubscription = AppLinks().uriLinkStream.listen(
      _processIncomingUris,
    );

    if (PlatformInfos.isAndroid) {
      final shortcuts = FlutterShortcuts();
      shortcuts.initialize().then(
        (_) => shortcuts.listenAction((action) {
          if (!mounted) return;
          UrlLauncher(context, action).launchUrl();
        }),
      );
    }
  }

  Timer? _cacheSaveTimer;
  Timer? _roomCacheSaveTimer;

  /// Debounced persistence of the chat list so a burst of sync updates
  /// (or a send-triggered refresh) doesn't hammer SharedPreferences with
  /// dozens of jsonEncode + setString writes per second on the main isolate.
  void scheduleRoomCacheSave({
    Duration delay = const Duration(seconds: 1),
  }) {
    _roomCacheSaveTimer?.cancel();
    _roomCacheSaveTimer = Timer(delay, () {
      if (!mounted) return;
      final client = Matrix.of(context).client;
      if (client.prevBatch != null && client.rooms.isNotEmpty) {
        ChatListCacheService.saveRooms(client.rooms);
      }
    });
  }

  void _preloadChats() {
    // Preload chat timelines in background — instant opens.
    // preloadRooms sorts by most recent and limits to 40.
    final client = Matrix.of(context).client;
    Future.microtask(() async {
      final rooms = client.rooms
          .where((r) => r.isDirectChat || !r.isSpace)
          .toList();
      TimelineCache.preloadRooms(rooms);
      ChatListCacheService.saveRooms(client.rooms);
    });

    // Save a lightweight cache of the chat list every 30s for instant startup.
    _cacheSaveTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (!mounted) return;
        final client = Matrix.of(context).client;
        if (client.prevBatch != null && client.rooms.isNotEmpty) {
          ChatListCacheService.saveRooms(client.rooms);
        }
      },
    );
  }

  @override
  void initState() {
    WidgetsBinding.instance.addObserver(this);
    _initReceiveSharingIntent();

    scrollController.addListener(_onScroll);
    AppSettingsNotifier.of(
      AppSettings.showBridgeFilter.key,
    ).addListener(_onBridgeFilterSettingChanged);
    _waitForFirstSync();
    _hackyWebRTCFixForWeb();
    _preloadChats();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) {
        searchServer = Matrix.of(
          context,
        ).store.getString(_serverStoreNamespace);
        Matrix.of(
          context,
        ).backgroundPush?.setupPush(Matrix.of(context).widget.clients);
        UpdateNotifier.showUpdateSnackBar(context);
        _maybeAskForScreenWake();
      }

      // Detecteer de aanwezige bridge-netwerken meteen, zodat de
      // netwerkfilter beschikbaar is zodra de lijst te zien is.
      if (mounted && syncBridgeTypes()) {
        setState(() {});
      }

      // Workaround for system UI overlay style not applied on app start
      SystemChrome.setSystemUIOverlayStyle(
        Theme.of(context).appBarTheme.systemOverlayStyle!,
      );
    });

    // checkForUpdates disabled

    super.initState();
  }

  /// Vraagt één keer of het scherm mag oplichten bij een melding.
  ///
  /// Op Android 14 en nieuwer staat de toestemming voor een full-screen
  /// intent standaard uit. Zonder die toestemming blijft het scherm donker
  /// als er een melding binnenkomt. We vragen het één keer en verwijzen
  /// daarna naar Instellingen -> Meldingen.
  Future<void> _maybeAskForScreenWake() async {
    if (!PlatformInfos.isAndroid) return;
    if (AppSettings.askedForScreenWake.value) return;
    final allowed = await ScreenWakePermission.canWakeScreen();
    if (!mounted) return;
    // Vraag het maar één keer, ook als de gebruiker 'Later' kiest.
    await AppSettings.askedForScreenWake.setItem(true);
    if (!mounted) return;
    if (allowed) return;
    final l10n = L10n.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.wakeScreenTitle),
        content: Text(l10n.wakeScreenBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.wakeScreenLater),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              ScreenWakePermission.openSettings();
            },
            child: Text(l10n.wakeScreenOpenSettings),
          ),
        ],
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final spaceId = GoRouterState.of(context).uri.queryParameters['space'];
    if (spaceId != null &&
        spaceId.isNotEmpty &&
        spaceId != _activeSpaceId) {
      setActiveSpace(spaceId);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // When app resumes, invalidate the filtered rooms cache and trigger a sync
    // so push notifications show up immediately in the chat list.
    if (state == AppLifecycleState.resumed) {
      _invalidateRoomCache();
      // Forceer een sync zodat de chat list direct de nieuwste rooms toont.
      // De StreamBuilder reageert op SyncStatus.finished.
      final client = Matrix.of(context).client;
      unawaited(
        client.oneShotSync().then((_) {
          if (mounted) setState(() {});
        }).catchError((e) {
          Logs().w('Resume sync failed', e);
          return null;
        }),
      );

      // Share-intent opnieuw ophalen bij terugkeer naar de voorgrond.
      //
      // WAAROM DIT NODIG IS. De plugin levert een share op twee manieren:
      // via getInitialMedia() (eenmalig, bij het opzetten) en via de
      // media-stream (doorlopend). In de praktijkmeting kwam een share vanuit
      // Google Foto's alleen binnen als `share_initialmedia aantal=0`,
      // gevolgd door `share_afgebroken reden=geen-bestanden` — en de stream
      // zweeg volledig. Het intent had de app dus wél bereikt (de app werd op
      // dat moment gestart) maar de eenmalige uitlezing leverde niets op.
      //
      // Door het bij elke resume opnieuw te vragen vangen we precies dat
      // geval: het intent staat dan alsnog op de activity. De dedupe hierna
      // (op genormaliseerd pad) zorgt dat een bestand nooit twee keer
      // verstuurd wordt, ook niet als beide routes hetzelfde bestand leveren.
      ReceiveSharingIntent.instance.getInitialMedia().then(
        (files) {
          if (files.isEmpty) return;
          ShareEventLog().add('share_herlezen', {'aantal': files.length});
          _processIncomingSharedMedia(files);
        },
        onError: (e) {
          ShareEventLog().add('share_herlezen-fout', {'fout': '$e'});
        },
      );
    }
  }

  void _invalidateRoomCache() {
    _lastBridgeSync = DateTime(2000);
    _lastUnreadCalc = DateTime(2000);
  }

  @override
  void didPopNext() {
    // Returning from a chat screen: refresh list immediately.
    _invalidateRoomCache();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cacheSaveTimer?.cancel();
    _roomCacheSaveTimer?.cancel();
    _intentDataStreamSubscription?.cancel();
    _intentFileStreamSubscription?.cancel();
    _intentUriStreamSubscription?.cancel();
    scrollController.removeListener(_onScroll);
    AppSettingsNotifier.of(
      AppSettings.showBridgeFilter.key,
    ).removeListener(_onBridgeFilterSettingChanged);
    _clientStream.close();
    searchController.dispose();
    searchFocusNode.dispose();
    tabScrollController.dispose();
    _coolDown?.cancel();
    scrolledToTop.dispose();
    super.dispose();
  }

  void chatContextAction(
    Room room,
    BuildContext posContext, [
    Room? space,
  ]) async {
    final overlay =
        Overlay.of(posContext).context.findRenderObject() as RenderBox;

    final button = posContext.findRenderObject() as RenderBox;

    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(const Offset(0, -65), ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero) + const Offset(-50, 0),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );

    final displayname = room.getLocalizedDisplayname(
      MatrixLocals(L10n.of(context)),
    );

    final spacesWithPowerLevels = room.client.rooms
        .where(
          (space) =>
              space.isSpace &&
              space.canChangeStateEvent(EventTypes.SpaceChild) &&
              !space.spaceChildren.any((c) => c.roomId == room.id),
        )
        .toList();

    final action = await showMenu<ChatContextAction>(
      context: posContext,
      position: position,
      items: [
        PopupMenuItem(
          value: ChatContextAction.open,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!AppSettings.hideAvatarsInInvites.value ||
                  room.membership != Membership.invite)
                Avatar(
                  mxContent: room.avatar,
                  size: Avatar.defaultSize / 2,
                  name: displayname,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayname,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  overflow: .ellipsis,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        if (space != null)
          PopupMenuItem(
            value: ChatContextAction.goToSpace,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!AppSettings.hideAvatarsInInvites.value ||
                    room.membership != Membership.invite)
                  Avatar(
                    mxContent: space.avatar,
                    size: Avatar.defaultSize / 2,
                    name: space.getLocalizedDisplayname(),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    L10n.of(context).goToSpace(space.getLocalizedDisplayname()),
                  ),
                ),
              ],
            ),
          ),
        if (room.membership == Membership.join) ...[
          PopupMenuItem(
            value: ChatContextAction.mute,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  room.pushRuleState == PushRuleState.notify
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_off,
                ),
                const SizedBox(width: 12),
                Text(
                  room.pushRuleState == PushRuleState.notify
                      ? L10n.of(context).muteChat
                      : L10n.of(context).unmuteChat,
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: ChatContextAction.markUnread,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  room.markedUnread
                      ? Icons.mark_as_unread
                      : Icons.mark_as_unread_outlined,
                ),
                const SizedBox(width: 12),
                Text(
                  room.markedUnread
                      ? L10n.of(context).markAsRead
                      : L10n.of(context).markAsUnread,
                ),
              ],
            ),
          ),
          if (!room.isLowPriority)
            PopupMenuItem(
              value: ChatContextAction.favorite,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    room.isFavourite ? Icons.push_pin : Icons.push_pin_outlined,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    room.isFavourite
                        ? L10n.of(context).unpin
                        : L10n.of(context).pin,
                  ),
                ],
              ),
            ),
          if (!room.isFavourite)
            PopupMenuItem(
              value: ChatContextAction.lowPriority,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    room.isLowPriority
                        ? Icons.low_priority
                        : Icons.low_priority_outlined,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    room.isFavourite
                        ? L10n.of(context).unsetLowPriority
                        : L10n.of(context).setLowPriority,
                  ),
                ],
              ),
            ),
          if (spacesWithPowerLevels.isNotEmpty)
            PopupMenuItem(
              value: ChatContextAction.addToSpace,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.group_work_outlined),
                  const SizedBox(width: 12),
                  Text(L10n.of(context).addToSpace),
                ],
              ),
            ),
        ],
        if (room.membership == Membership.invite)
          PopupMenuItem(
            value: ChatContextAction.join,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Text(
                  L10n.of(context).accept,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        if (room.isDirectChat || room.membership == Membership.invite)
          PopupMenuItem(
            value: ChatContextAction.block,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.block_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 12),
                Text(
                  L10n.of(context).block,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ),
          ),
        PopupMenuItem(
          value: ChatContextAction.leave,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.delete_outlined,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 12),
              Text(
                room.membership == Membership.invite
                    ? L10n.of(context).delete
                    : L10n.of(context).leave,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (action == null) return;
    if (!mounted) return;

    switch (action) {
      case ChatContextAction.join:
        final joinResult = await showFutureLoadingSnackbar(
          context: context,
          future: () async {
            final waitForRoom = room.client.waitForRoomInSync(
              room.id,
              join: true,
            );
            await room.join();
            await waitForRoom;
          },
          exceptionContext: ExceptionContext.joinRoom,
        );
        if (joinResult.error != null) return;
        return;
      case ChatContextAction.open:
        onChatTap(room);
        return;
      case ChatContextAction.goToSpace:
        setActiveSpace(space!.id);
        return;
      case ChatContextAction.favorite:
        await showFutureLoadingSnackbar(
          context: context,
          future: () => room.setFavourite(!room.isFavourite),
        );
        return;
      case ChatContextAction.lowPriority:
        await showFutureLoadingSnackbar(
          context: context,
          future: () => room.setLowPriority(!room.isLowPriority),
        );
        return;
      case ChatContextAction.markUnread:
        final nieuwWaarde = !room.markedUnread;
        await showFutureLoadingSnackbar(
          context: context,
          future: () => room.markUnread(nieuwWaarde),
        );
        if (!nieuwWaarde) {
          unawaited(room.markeerLokaalGelezen());
        }
        return;
      case ChatContextAction.mute:
        await showFutureLoadingSnackbar(
          context: context,
          future: () => room.setPushRuleState(
            room.pushRuleState == PushRuleState.notify
                ? PushRuleState.mentionsOnly
                : PushRuleState.notify,
          ),
        );
        return;
      case ChatContextAction.leave:
        final confirmed = await showOkCancelAlertDialog(
          context: context,
          title: L10n.of(context).areYouSure,
          message: L10n.of(context).archiveRoomDescription,
          okLabel: L10n.of(context).leave,
          cancelLabel: L10n.of(context).cancel,
          isDestructive: true,
        );
        if (confirmed == OkCancelResult.cancel) return;
        if (!mounted) return;

        await showFutureLoadingSnackbar(context: context, future: room.leave);

        return;
      case ChatContextAction.addToSpace:
        final space = await showModalActionPopup(
          context: context,
          title: L10n.of(context).space,
          actions: spacesWithPowerLevels
              .map(
                (space) => AdaptiveModalAction(
                  value: space,
                  label: space.getLocalizedDisplayname(
                    MatrixLocals(L10n.of(context)),
                  ),
                ),
              )
              .toList(),
        );
        if (!mounted) return;
        if (space == null) return;
        await showFutureLoadingSnackbar(
          context: context,
          future: () => space.setSpaceChild(room.id),
        );
      case ChatContextAction.block:
        final userId = room
            .getState(EventTypes.RoomMember, room.client.userID!)
            ?.senderId;
        context.go('/rooms/settings/security/ignorelist', extra: userId);
    }
  }

  void dismissStatusList() async {
    final result = await showOkCancelAlertDialog(
      title: L10n.of(context).hidePresences,
      context: context,
    );
    if (result == OkCancelResult.ok) {
      AppSettings.showPresences.setItem(false);
      if (!mounted) return;
      setState(() {});
    }
  }

  bool waitForFirstSync = false;

  Future<void> _waitForFirstSync() async {
    final router = GoRouter.of(context);
    final client = Matrix.of(context).client;
    await client.roomsLoading;
    await client.accountDataLoading;
    await client.userDeviceKeysLoading;
    if (client.prevBatch == null) {
      await client.onSyncStatus.stream.firstWhere(
        (status) => status.status == SyncStatus.finished,
      );

      if (!mounted) return;
      setState(() {
        waitForFirstSync = true;
      });
    }
    if (!mounted) return;
    setState(() {
      waitForFirstSync = true;
    });

    if (client.userDeviceKeys[client.userID!]?.deviceKeys.values.any(
          (device) => !device.verified && !device.blocked,
        ) ??
        false) {
      late final ScaffoldFeatureController controller;
      final theme = Theme.of(context);
      controller = ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 15),
          showCloseIcon: true,
          backgroundColor: theme.colorScheme.errorContainer,
          closeIconColor: theme.colorScheme.onErrorContainer,
          content: Text(
            L10n.of(context).oneOfYourDevicesIsNotVerified,
            style: TextStyle(color: theme.colorScheme.onErrorContainer),
          ),
          action: SnackBarAction(
            onPressed: () {
              controller.close();
              router.go('/rooms/settings/devices');
            },
            textColor: theme.colorScheme.onErrorContainer,
            label: L10n.of(context).settings,
          ),
        ),
      );
    }
  }

  void setActiveFilter(ActiveFilter filter) {
    setState(() {
      activeFilter = filter;
      resetPagination(); // Reset pagination bij filter wijziging
    });
    // Scroll de tab-balk zodat het nieuwe filter zichtbaar is, maar alleen
    // bij een echte wissel. De header-rebuilds door sync/tijd mogen de balk
    // niet telkens terugspringen naar links.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!tabScrollController.hasClients) return;
      final filters = [
        ActiveFilter.allChats,
        ActiveFilter.unread,
        ActiveFilter.groups,
        ActiveFilter.pinned,
        ActiveFilter.favorites,
      ];
      final activeIndex = filters.indexOf(filter);
      if (activeIndex < 0) return;
      const tabWidth = 104.0;
      final viewport = tabScrollController.position.viewportDimension;
      final target = (activeIndex * tabWidth - viewport / 2 + tabWidth / 2)
          .clamp(0.0, tabScrollController.position.maxScrollExtent);
      if ((tabScrollController.offset - target).abs() > 16) {
        tabScrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void setActiveClient(Client client) {
    context.go('/rooms');
    setState(() {
      activeFilter = ActiveFilter.allChats;
      _activeSpaceId = null;
      Matrix.of(context).setActiveClient(client);
    });
    _clientStream.add(client);
  }

  void setActiveBundle(String bundle) {
    context.go('/rooms');
    setState(() {
      _activeSpaceId = null;
      Matrix.of(context).activeBundle = bundle;
      if (!Matrix.of(
        context,
      ).currentBundle!.any((client) => client == Matrix.of(context).client)) {
        Matrix.of(
          context,
        ).setActiveClient(Matrix.of(context).currentBundle!.first);
      }
    });
  }

  void editBundlesForAccount(String? userId, String? activeBundle) async {
    final l10n = L10n.of(context);
    final client = Matrix.of(
      context,
    ).widget.clients[Matrix.of(context).getClientIndexByMatrixId(userId!)];
    final action = await showModalActionPopup<EditBundleAction>(
      context: context,
      title: L10n.of(context).editBundlesForAccount,
      cancelLabel: L10n.of(context).cancel,
      actions: [
        AdaptiveModalAction(
          value: EditBundleAction.addToBundle,
          label: L10n.of(context).addToBundle,
        ),
        if (activeBundle != client.userID)
          AdaptiveModalAction(
            value: EditBundleAction.removeFromBundle,
            label: L10n.of(context).removeFromBundle,
          ),
      ],
    );
    if (!mounted) return;
    if (action == null) return;
    switch (action) {
      case EditBundleAction.addToBundle:
        final bundle = await showTextInputDialog(
          context: context,
          title: l10n.bundleName,
          hintText: l10n.bundleName,
        );
        if (!mounted) return;
        if (bundle == null || bundle.isEmpty) return;
        await showFutureLoadingSnackbar(
          context: context,
          future: () => client.setAccountBundle(bundle),
        );
        break;
      case EditBundleAction.removeFromBundle:
        if (!mounted) return;
        await showFutureLoadingSnackbar(
          context: context,
          future: () => client.removeFromAccountBundle(activeBundle!),
        );
    }
  }

  bool get displayBundles =>
      Matrix.of(context).hasComplexBundles &&
      Matrix.of(context).accountBundles.keys.length > 1;

  String? get secureActiveBundle {
    if (Matrix.of(context).activeBundle == null ||
        !Matrix.of(
          context,
        ).accountBundles.keys.contains(Matrix.of(context).activeBundle)) {
      return Matrix.of(context).accountBundles.keys.first;
    }
    return Matrix.of(context).activeBundle;
  }

  void resetActiveBundle() {
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      if (!mounted) return;
      setState(() {
        Matrix.of(context).activeBundle = null;
      });
    });
  }

  @override
  Widget build(BuildContext context) => ChatListView(this);

  void _hackyWebRTCFixForWeb() {
    ChatList.contextForVoip = context;
  }

  Future<void> dehydrate() => Matrix.of(context).dehydrateAction(context);
}

enum EditBundleAction { addToBundle, removeFromBundle }

enum InviteActions { accept, decline, block }

enum ChatContextAction {
  join,
  open,
  goToSpace,
  favorite,
  lowPriority,
  markUnread,
  mute,
  leave,
  addToSpace,
  block,
}
