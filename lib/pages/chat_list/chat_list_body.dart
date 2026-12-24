import 'package:Pulsly/pages/favorites/favorites_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/models/cached_room.dart';
import 'package:Pulsly/pages/chat_list/chat_list.dart';
import 'package:Pulsly/pages/chat_list/cached_chat_list_item.dart';
import 'package:Pulsly/pages/chat_list/chat_list_item.dart';
import 'package:Pulsly/pages/chat_list/chat_list_legacy_header.dart';
import 'package:Pulsly/pages/chat_list/bridge_filter_bar.dart';
import 'package:Pulsly/pages/chat_list/bridge_network_diagnose_sheet.dart';
import 'package:Pulsly/pages/chat_list/dummy_chat_list_item.dart';
import 'package:Pulsly/pages/chat_list/search_title.dart';
import 'package:Pulsly/pages/chat_list/space_view.dart';
import 'package:Pulsly/pages/chat_list/status_msg_list.dart';
import 'package:Pulsly/pages/dialer/back_to_call_button.dart';
import 'package:Pulsly/shortcuts/chat_list/chat_list_shortcuts.dart';
import 'package:Pulsly/utils/show_profile.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/public_room_dialog.dart';
import 'package:Pulsly/widgets/avatar.dart';
import 'package:Pulsly/widgets/mini_audio_player.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/widgets/matrix.dart';
import 'chat_list_header.dart';
import 'package:Pulsly/pages/chat_search/chat_search_message_tab.dart';
import 'package:Pulsly/utils/date_time_extension.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:go_router/go_router.dart';

class ChatListViewBody extends StatelessWidget {
  final ChatListController controller;

  const ChatListViewBody(this.controller, {super.key});


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final client = Matrix.of(context).client;
    final activeSpace = controller.activeSpaceId;
    if (controller.activeFilter == .favorites) {
      return FavoritesPage(
        onBack: () => controller.setActiveFilter(ActiveFilter.allChats),
      );
    }
    if (activeSpace != null) {
      return SpaceView(
        key: ValueKey(activeSpace),
        spaceId: activeSpace,
        onBack: controller.clearActiveSpace,
        onChatTab: (room) => controller.onChatTap(room),
        onChatContext: (room, context) =>
            controller.chatContextAction(room, context),
        activeChat: controller.activeChat,
        toParentSpace: controller.setActiveSpace,
      );
    }
    final spaces = client.rooms.where((r) => r.isSpace);
    final spaceDelegateCandidates = <String, Room>{};
    for (final space in spaces) {
      for (final spaceChild in space.spaceChildren) {
        final roomId = spaceChild.roomId;
        if (roomId == null) continue;
        spaceDelegateCandidates[roomId] = space;
      }
    }

    final publicRooms = controller.roomSearchResult?.chunk
        .where((room) => room.roomType != 'm.space')
        .toList();
    final publicSpaces = controller.roomSearchResult?.chunk
        .where((room) => room.roomType == 'm.space')
        .toList();
    final userSearchResult = controller.userSearchResult;
    const dummyChatCount = 4;
    final filter = controller.searchController.text.toLowerCase();

    return StreamBuilder(
      key: ValueKey(client.userID.toString()),
      // FluffyChat-style: rebuild on every sync that touches a room. The SDK
      // sorts client.rooms in place and updates room.lastEvent itself, so
      // filtering the already-sorted list gives the correct order and preview.
      stream: client.onSync.stream.where((s) => s.hasRoomUpdate),
      builder: (context, _) {
        controller.syncBridgeTypes();
        // Bewaar de chat list cache (gedebouncet) zodat de volgorde altijd
        // up-to-date is bij koude start, zonder per-sync main-thread writes.
        controller.scheduleRoomCacheSave();
        final visiblePage = controller.isSearchMode
            ? null
            : controller.getVisibleRoomsPage();
        final rooms = controller.isSearchMode
            ? controller.searchRooms
            : visiblePage!.rooms;
        final hasMoreRooms = visiblePage?.hasMore ?? false;

        return ChatListShortcuts(
          onPreviousChat: () {
            if (controller.activeChat == null) return;
            if (rooms.isEmpty) return;
            var i = rooms.indexWhere(
              (room) => room.id == controller.activeChat,
            );
            if (i == -1) return;
            i = (i - 1 + rooms.length) % rooms.length;
            controller.onChatTap(rooms[i]);
          },
          onNextChat: () {
            if (controller.activeChat == null) return;
            if (rooms.isEmpty) return;
            var i = rooms.indexWhere(
              (room) => room.id == controller.activeChat,
            );
            if (i == -1) return;
            i = (i + 1) % rooms.length;
            controller.onChatTap(rooms[i]);
          },
          child: SafeArea(
            child: CustomScrollView(
              controller: controller.scrollController,
              slivers: [
                if (AppSettings.useLegacyChatListAppBar.value)
                  ChatListLegacyHeader(controller: controller)
                else
                  ChatListHeader(controller: controller),
                // Netwerkfilter: toon per bridge-netwerk (WhatsApp, Telegram,
                // Signal, Discord, Slack, Matrix) welke netwerken zichtbaar
                // zijn, inclusief ongelezen-tellers.
                if (AppSettings.showBridgeFilter.value &&
                    !controller.isSearchMode &&
                    controller.allBridgeTypes.isNotEmpty)
                  SliverToBoxAdapter(
                    child: BridgeFilterBar(
                      allBridgeTypes: controller.allBridgeTypes,
                      visibleBridgeTypes: controller.visibleBridgeTypes,
                      unreadCounts: controller.unreadBridgeCounts,
                      onChanged: controller.setVisibleBridgeTypes,
                      onDiagnose: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) =>
                            const BridgeNetworkDiagnoseSheet(),
                      ),
                    ),
                  ),
                // WhatsApp-stijl "Gearchiveerd"-balk bovenaan de chatlijst.
                if (!controller.isSearchMode &&
                    controller.activeFilter == ActiveFilter.allChats &&
                    client.prevBatch != null)
                  SliverToBoxAdapter(
                    child: InkWell(
                      onTap: () => context.go('/rooms/archive'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.archive_outlined,
                              size: 22,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              child: Text(
                                L10n.of(context).archive,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                SliverList(
                  delegate: SliverChildListDelegate([
                    if (controller.isSearchMode) ...[
                      Padding(
                        padding: const .all(8),
                        child: Center(
                          child: SegmentedButton<SearchScope>(
                            segments: [
                              ButtonSegment(
                                value: SearchScope.local,
                                label: Text(L10n.of(context).chats),
                                icon: const Icon(Icons.chat_bubble_outline),
                              ),
                              ButtonSegment(
                                value: SearchScope.public,
                                label: Text(L10n.of(context).publicRooms),
                                icon: const Icon(Icons.explore_outlined),
                              ),
                            ],
                            selected: {controller.searchScope},
                            onSelectionChanged:
                                (Set<SearchScope> newSelection) {
                                  controller.setSearchScope(newSelection.first);
                                  controller.triggerSearch();
                                },
                          ),
                        ),
                      ),
                      if (controller.searchScope == SearchScope.public) ...[
                        Padding(
                          padding: const .all(8),
                          child: SearchTitle(
                            title: L10n.of(context).publicRooms,
                            icon: const Icon(Icons.explore_outlined),
                          ),
                        ),
                        PublicRoomsHorizontalList(publicRooms: publicRooms),
                        Padding(
                          padding: const .all(8),
                          child: SearchTitle(
                            title: L10n.of(context).publicSpaces,
                            icon: const Icon(Icons.workspaces_outlined),
                          ),
                        ),
                        PublicRoomsHorizontalList(publicRooms: publicSpaces),
                      ],
                      if (controller.searchScope == SearchScope.local) ...[
                        // Globale berichtzoekresultaten (server-API, alle
                        // chats tegelijk). Zonder dit blok werden de
                        // resultaten wel gezocht maar nooit getoond.
                        if (controller.allMessagesSearchResult != null &&
                            controller.allMessagesSearchResult!.isNotEmpty) ...[
                          Padding(
                            padding: const .all(8),
                            child: SearchTitle(
                              title: L10n.of(context).globalMessageSearch,
                              icon: const Icon(Icons.manage_search_outlined),
                            ),
                          ),
                          ...controller.allMessagesSearchResult!.map(
                            (event) => _GlobalMessageSearchTile(
                              event: event,
                              query: controller.searchController.text.trim(),
                            ),
                          ),
                        ],
                        Padding(
                          padding: const .all(8),
                          child: SearchTitle(
                            title: L10n.of(context).users,
                            icon: const Icon(Icons.group_outlined),
                          ),
                        ),
                        AnimatedContainer(
                          clipBehavior: Clip.hardEdge,
                          decoration: const BoxDecoration(),
                          height:
                              userSearchResult == null ||
                                  userSearchResult.results.isEmpty
                              ? 0
                              : 106,
                          duration: FluffyThemes.animationDuration,
                          curve: FluffyThemes.animationCurve,
                          child: userSearchResult == null
                              ? null
                              : ListView.builder(
                                  key: ValueKey('user_search_list'),
                                  scrollDirection: Axis.horizontal,
                                  itemCount: userSearchResult.results.length,
                                  itemBuilder: (context, i) => _SearchItem(
                                    key: ValueKey(
                                      userSearchResult.results[i].userId,
                                    ),
                                    title:
                                        userSearchResult
                                            .results[i]
                                            .displayName ??
                                        userSearchResult
                                            .results[i]
                                            .userId
                                            .localpart ??
                                        L10n.of(context).unknownDevice,
                                    avatar:
                                        userSearchResult.results[i].avatarUrl,
                                    onPressed: () => showProfile(
                                      context: context,
                                      profile: userSearchResult.results[i],
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ],
                    if (!controller.isSearchMode &&
                        AppSettings.showPresences.value)
                      GestureDetector(
                        onLongPress: () => controller.dismissStatusList(),
                        child: StatusMessageList(),
                      ),
                    if (!FluffyThemes.isColumnMode(context)) ...[
                      const BackToCallButton(),
                      const MiniAudioPlayer(),
                    ],
                    if (controller.isSearchMode)
                      Padding(
                        padding: const .all(8),
                        child: SearchTitle(
                          title: L10n.of(context).chats,
                          icon: const Icon(Icons.forum_outlined),
                        ),
                      ),
                    if (client.prevBatch != null &&
                        rooms.isEmpty &&
                        !controller.isSearchMode) ...[
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DummyChatListItem(
                                    opacity: 0.5,
                                    animate: false,
                                  ),
                                  DummyChatListItem(
                                    opacity: 0.3,
                                    animate: false,
                                  ),
                                ],
                              ),
                              Icon(
                                CupertinoIcons.chat_bubble_text_fill,
                                size: 128,
                                color: theme.colorScheme.secondary,
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Text(
                              client.rooms.isEmpty
                                  ? L10n.of(context).noChatsFoundHere
                                  : L10n.of(context).noMoreChatsFound,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                color: theme.colorScheme.secondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ]),
                ),
                if (client.prevBatch == null)
                  FutureBuilder<List<CachedRoom>?>(
                    future: controller.cachedRoomsFuture,
                    builder: (context, cacheSnapshot) {
                      final cachedRooms = cacheSnapshot.data;
                      if (cachedRooms != null && cachedRooms.isNotEmpty) {
                        return SliverList.builder(
                          itemCount: cachedRooms.length,
                          itemBuilder: (context, i) => CachedChatListItem(
                            room: cachedRooms[i],
                            onTap: null, // Disabled while syncing; real list replaces soon.
                          ),
                        );
                      }
                      return SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => DummyChatListItem(
                            opacity: (dummyChatCount - i) / dummyChatCount,
                            animate: true,
                          ),
                          childCount: dummyChatCount,
                        ),
                      );
                    },
                  ),
                if (client.prevBatch != null)
                  SliverList.builder(
                    itemCount: rooms.length + (hasMoreRooms ? 1 : 0),
                    itemBuilder: (BuildContext context, int i) {
                      if (i == rooms.length) {
                        return Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Center(
                            child: ElevatedButton.icon(
                              onPressed: controller.loadMoreRooms,
                              icon: const Icon(Icons.expand_more),
                              label: Text(L10n.of(context).loadMore),
                            ),
                          ),
                        );
                      }
                      final room = rooms[i];
                      final space = spaceDelegateCandidates[room.id];
                      final compact =
                          AppSettings.chatListCompactMode.value;
                      // Vastgepinde chats staan bovenaan (sortering in de
                      // controller). Toon één sectiekop per groep.
                      final isPinned = room.isFavourite;
                      final vorigeWasPinned =
                          i > 0 && rooms[i - 1].isFavourite;
                      return Dismissible(
                        key: ValueKey('dismiss_${room.id}'),
                        // Niet echt verwijderen: de actie wordt uitgevoerd,
                        // daarna blijft de rij staan.
                        confirmDismiss: (direction) async {
                          if (direction == DismissDirection.startToEnd) {
                            // Swipe naar rechts → vastpinnen/losmaken.
                            await room.setFavourite(!room.isFavourite);
                          } else {
                            // Swipe naar links → markeren als gelezen
                            // (alleen zinvol als er ongelezen berichten zijn).
                            if (room.notificationCount > 0) {
                              await room.setReadMarker(
                                room.lastEvent?.eventId,
                              );
                            }
                          }
                          return false;
                        },
                        background: Container(
                          color: theme.whatsAppBadgeColor,
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.only(left: 24),
                          child: Icon(
                            isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                            color: const Color(0xFF0B141A),
                          ),
                        ),
                        secondaryBackground: Container(
                          color: theme.readReceiptBlue,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 24),
                          child: const Icon(
                            Icons.done_all,
                            color: Colors.white,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!compact && isPinned && i == 0)
                              _ChatListSectionHeader(
                                label: L10n.of(context).pinned,
                              ),
                            if (!compact &&
                                !isPinned &&
                                (i == 0 || vorigeWasPinned))
                              _ChatListSectionHeader(
                                label: L10n.of(context).recent,
                              ),
                            ChatListItem(
                              room,
                              space: space,
                              key: Key('chat_list_item_${room.id}'),
                              filter: filter,
                              onTap: () => controller.onChatTap(room),
                              onLongPress: (context) => controller
                                  .chatContextAction(room, context, space),
                              activeChat: controller.activeChat == room.id,
                              firstElement: i == 0,
                              lastElement: rooms.length - 1 == i,
                              compactMode: compact,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: MediaQuery.of(context).padding.bottom + 80.0,
                  ),
                ), // FAB/GestureDetector bottom spacing
              ],
            ),
          ),
        );
      },
    );
  }
}

class PublicRoomsHorizontalList extends StatelessWidget {
  const PublicRoomsHorizontalList({super.key, required this.publicRooms});

  final List<PublishedRoomsChunk>? publicRooms;

  @override
  Widget build(BuildContext context) {
    final publicRooms = this.publicRooms;
    return AnimatedContainer(
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(),
      height: publicRooms == null || publicRooms.isEmpty ? 0 : 106,
      duration: FluffyThemes.animationDuration,
      curve: FluffyThemes.animationCurve,
      child: publicRooms == null
          ? const SizedBox.shrink()
          : ListView.builder(
              key: ValueKey('public_rooms_list'),
              scrollDirection: Axis.horizontal,
              itemCount: publicRooms.length,
              itemBuilder: (context, i) => _SearchItem(
                title:
                    publicRooms[i].name ??
                    publicRooms[i].canonicalAlias?.localpart ??
                    L10n.of(context).group,
                avatar: publicRooms[i].avatarUrl,
                onPressed: () => showAdaptiveDialog(
                  context: context,
                  useRootNavigator: false,
                  builder: (c) => PublicRoomDialog(
                    roomAlias:
                        publicRooms[i].canonicalAlias ?? publicRooms[i].roomId,
                    chunk: publicRooms[i],
                  ),
                ),
              ),
            ),
    );
  }
}

class _SearchItem extends StatelessWidget {
  final String title;
  final Uri? avatar;
  final void Function() onPressed;

  const _SearchItem({
    super.key,
    required this.title,
    this.avatar,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onPressed,
    child: SizedBox(
      width: 84,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Avatar(mxContent: avatar, name: title),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text(
              title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Resultaat van de globale berichtzoekopdracht (alle chats tegelijk).
///
/// Toont kamernaam + afzender + gemarkeerde tekst; tik opent de kamer op het
/// bericht (zelfde als in de chat-zoekpagina).
class _GlobalMessageSearchTile extends StatelessWidget {
  final Event event;
  final String query;

  const _GlobalMessageSearchTile({required this.event, required this.query});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final client = Matrix.of(context).client;
    final room = client.getRoomById(event.roomId ?? '');
    final kamerNaam = room == null
        ? (event.roomId ?? '')
        : room.getLocalizedDisplayname(MatrixLocals(l10n));
    final sender = event.senderFromMemoryOrFallback;
    final afzender = sender.calcDisplayname(i18n: MatrixLocals(l10n));
    final body = event
        .calcLocalizedBodyFallback(
          plaintextBody: true,
          removeMarkdown: true,
          MatrixLocals(l10n),
        )
        .trim();
    final eventUri = Uri(
      pathSegments: ['rooms', event.roomId ?? ''],
      queryParameters: {'event': event.eventId},
    );

    return ListTile(
      onTap: () => context.go('/$eventUri'),
      leading: Avatar(mxContent: sender.avatarUrl, name: afzender, size: 32),
      title: Text(kamerNaam, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$afzender · ${event.originServerTs.localizedTimeShort(context)}',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          BodyWithHighlight(text: body, query: query, maxLines: 3),
        ],
      ),
      trailing: const Icon(Icons.chevron_right_outlined),
    );
  }
}

/// Kleine sectiekop boven de vastgepinde en recente chats.
class _ChatListSectionHeader extends StatelessWidget {
  final String label;

  const _ChatListSectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Semantics(
        header: true,
        child: Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
