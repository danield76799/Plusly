import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/pages/chat_search/chat_search_links_tab.dart';
import 'package:Pulsly/pages/chat_search/chat_search_view.dart';
import 'package:Pulsly/utils/fuzzy_search.dart';
import 'package:Pulsly/widgets/matrix.dart';

class ChatSearchPage extends StatefulWidget {
  final String roomId;
  final int initialTab;
  const ChatSearchPage({required this.roomId, this.initialTab = 0, super.key});

  @override
  ChatSearchController createState() => ChatSearchController();
}

class ChatSearchController extends State<ChatSearchPage>
    with SingleTickerProviderStateMixin {
  Room? get room => Matrix.of(context).client.getRoomById(widget.roomId);

  final TextEditingController searchController = TextEditingController();
  late final TabController tabController;

  final List<Event> messages = [];
  final List<Event> images = [];
  final List<Event> links = [];
  final List<Event> files = [];

  String? messagesNextBatch;
  String? imagesNextBatch;
  String? linksNextBatch;
  String? filesNextBatch;

  bool messagesEndReached = false;
  bool imagesEndReached = false;
  bool linksEndReached = false;
  bool filesEndReached = false;

  bool isLoading = false;

  /// Debounce-timer voor live zoeken (typen → even wachten → zoeken).
  Timer? _zoekTimer;
  DateTime? searchedUntil;

  // Search filters
  String? filterSenderId;
  DateTime? filterFromDate;
  DateTime? filterToDate;

  List<Event> _applyFilters(List<Event> events) {
    return events.where((event) {
      if (filterSenderId != null && event.senderId != filterSenderId) {
        return false;
      }
      if (filterFromDate != null &&
          event.originServerTs.isBefore(filterFromDate!)) {
        return false;
      }
      if (filterToDate != null && event.originServerTs.isAfter(filterToDate!)) {
        return false;
      }
      return true;
    }).toList();
  }

  List<Event> _applyTextFilter(List<Event> events, String query) {
    final fuzzy = FuzzyQuery(query);
    if (fuzzy.isEmpty) return events;
    return events.where((e) {
      final filename = e.content.tryGet<String>('filename') ?? '';
      return fuzzy.matches(e.body) ||
          (filename.isNotEmpty && fuzzy.matches(filename));
    }).toList();
  }

  /// Haalt media-events rechtstreeks vanaf het nieuwste bericht achteruit op
  /// (zonder `room.prev_batch` te gebruiken, dat bij een gat in de lokale sync
  /// een hele maand kon overslaan). Voor onversleutelde kamers (zoals
  /// WhatsApp-bridges) filtert de server direct op `contains_url: true`.
  Future<({List<Event> events, String? nextBatch, DateTime? searchedUntil})>
  _fetchGalleryPage(
    Room room, {
    String? nextBatch,
    int limit = 150,
  }) async {
    final filter = <String, Object?>{
      'types': <String>[EventTypes.Message, EventTypes.Encrypted],
      if (!room.encrypted) 'contains_url': true,
    };
    final historyResult = await room.client.getRoomEvents(
      room.id,
      Direction.b,
      from: nextBatch,
      limit: limit,
      filter: jsonEncode(filter),
    );
    final rawEvents = historyResult.chunk
        .map((matrixEvent) => Event.fromMatrixEvent(matrixEvent, room))
        .toList();

    final mediaEvents = <Event>[];
    for (final raw in rawEvents) {
      var event = raw;
      if (event.type == EventTypes.Encrypted &&
          room.client.encryption != null) {
        try {
          event = await room.client.encryption!.decryptRoomEvent(
            event,
            store: false,
            updateType: EventUpdateType.history,
          );
        } catch (_) {
          continue;
        }
      }
      if ({MessageTypes.Image, MessageTypes.Video}.contains(event.messageType)) {
        mediaEvents.add(event);
      }
    }

    final end = historyResult.end;
    final hasMore =
        end != null &&
        end.isNotEmpty &&
        end != historyResult.start &&
        rawEvents.isNotEmpty;
    return (
      events: mediaEvents,
      nextBatch: hasMore ? end : null,
      searchedUntil: rawEvents.lastOrNull?.originServerTs,
    );
  }

  void restartSearch() {
    setState(() {
      messages.clear();
      images.clear();
      links.clear();
      files.clear();
      messagesNextBatch = imagesNextBatch = filesNextBatch = linksNextBatch =
          null;
      messagesEndReached =
          imagesEndReached =
              linksEndReached = filesEndReached = false;
      searchedUntil = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      startSearch();
    });
  }

  Future<void> startSearch() async {
    final room = this.room;
    if (room == null) return;

    switch (tabController.index) {
      case 0:
        final searchQuery = searchController.text.trim();
        final fuzzy = FuzzyQuery(searchQuery);
        if (fuzzy.isEmpty) return;
        setState(() {
          isLoading = true;
        });
        final result = await room.searchEvents(
          searchFunc: (event) {
            if (event.type != EventTypes.Message) return false;
            final filename = event.content.tryGet<String>('filename') ?? '';
            return fuzzy.matches(event.body) ||
                (filename.isNotEmpty && fuzzy.matches(filename));
          },
          nextBatch: messagesNextBatch,
          limit: 1500,
        );
        if (!mounted) return;
        var events = result.events;
        events = _applyTextFilter(events, searchQuery);
        events = _applyFilters(events);
        // Deduplicate by eventId
        final existingIds = messages.map((e) => e.eventId).toSet();
        events = events.where((e) => !existingIds.contains(e.eventId)).toList();
        setState(() {
          isLoading = false;
          messages.addAll(events);
          messagesNextBatch = result.nextBatch;
          messagesEndReached = result.nextBatch == null;
          searchedUntil = result.searchedUntil;
        });
        return;
      case 1:
        if (isLoading) return;
        setState(() {
          isLoading = true;
        });
        // Toon direct lokaal gecachete media terwijl de server-paginering
        // draait, zodat de galerij niet leeg blijft wachten.
        if (imagesNextBatch == null && images.isEmpty) {
          try {
            final localEvents = await room.client.database.getEventList(
              room,
              start: 0,
              limit: 200,
            );
            var localMedia = localEvents
                .where(
                  (event) => {
                    MessageTypes.Image,
                    MessageTypes.Video,
                  }.contains(event.messageType),
                )
                .toList();
            if (searchController.text.isNotEmpty) {
              localMedia = _applyTextFilter(localMedia, searchController.text);
            }
            localMedia = _applyFilters(localMedia);
            if (mounted && localMedia.isNotEmpty) {
              setState(() {
                images.addAll(localMedia);
              });
            }
          } catch (_) {}
        }
        try {
          final result = await _fetchGalleryPage(
            room,
            nextBatch: imagesNextBatch,
            limit: 150,
          );
          if (!mounted) return;
          var events = result.events;
          if (searchController.text.isNotEmpty) {
            events = _applyTextFilter(events, searchController.text);
          }
          events = _applyFilters(events);
          // Deduplicate by eventId
          final existingIds = images.map((e) => e.eventId).toSet();
          events = events
              .where((e) => !existingIds.contains(e.eventId))
              .toList();
          setState(() {
            isLoading = false;
            images.addAll(events);
            imagesNextBatch = result.nextBatch;
            imagesEndReached = result.nextBatch == null;
            searchedUntil = result.searchedUntil;
          });
        } catch (_) {
          if (mounted) {
            setState(() {
              isLoading = false;
            });
          }
        }
        return;
      case 2:
        setState(() {
          isLoading = true;
        });
        // Alleen berichten met een webadres. De URL-check zit in de
        // searchFunc zelf, zodat de server niet alles hoeft te trekken wat
        // toch niet in deze tab thuishoort.
        final result = await room.searchEvents(
          searchFunc: (event) => bevatLink(event.body),
          nextBatch: linksNextBatch,
        );
        if (!mounted) return;
        var linksEvents = result.events;
        if (searchController.text.isNotEmpty) {
          linksEvents = _applyTextFilter(
            linksEvents,
            searchController.text,
          );
        }
        linksEvents = _applyFilters(linksEvents);
        final bestaandeLinks = links.map((e) => e.eventId).toSet();
        linksEvents = linksEvents
            .where((e) => !bestaandeLinks.contains(e.eventId))
            .toList();
        setState(() {
          isLoading = false;
          links.addAll(linksEvents);
          linksNextBatch = result.nextBatch;
          linksEndReached = result.nextBatch == null;
          searchedUntil = result.searchedUntil;
        });
        return;
      case 3:
        setState(() {
          isLoading = true;
        });
        final result = await room.searchEvents(
          searchFunc: (event) =>
              event.messageType == MessageTypes.File ||
              (event.messageType == MessageTypes.Audio &&
                  !event.content.containsKey('org.matrix.msc3245.voice')),
          nextBatch: filesNextBatch,
          limit: 1500,
        );
        if (!mounted) return;
        var events = result.events;
        if (searchController.text.isNotEmpty) {
          events = _applyTextFilter(events, searchController.text);
        }
        events = _applyFilters(events);
        // Deduplicate by eventId
        final existingIds = files.map((e) => e.eventId).toSet();
        events = events.where((e) => !existingIds.contains(e.eventId)).toList();
        setState(() {
          isLoading = false;
          files.addAll(events);
          filesNextBatch = result.nextBatch;
          filesEndReached = result.nextBatch == null;
          searchedUntil = result.searchedUntil;
        });
        return;
      default:
        return;
    }
  }

  void _onTabChanged() {
    if (tabController.indexIsChanging) return;
    switch (tabController.index) {
      case 0:
        if (messages.isEmpty &&
            !messagesEndReached &&
            searchController.text.trim().isNotEmpty) {
          startSearch();
        }
        break;
      case 1:
        if (images.isEmpty && !imagesEndReached) {
          startSearch();
        }
        break;
      case 2:
        if (links.isEmpty && !linksEndReached) {
          startSearch();
        }
        break;
      case 3:
        if (files.isEmpty && !filesEndReached) {
          startSearch();
        }
        break;
    }
  }

  @override
  void initState() {
    super.initState();
    final initialIndex = widget.initialTab.clamp(0, 3);
    tabController = TabController(
      initialIndex: initialIndex,
      length: 4,
      vsync: this,
    );
    tabController.addListener(_onTabChanged);
    // Live zoeken: bij elke Änderung even wachten (400 ms) en dan opnieuw.
    searchController.addListener(_onZoektermGewijzigd);
    if (initialIndex > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) startSearch();
      });
    }
  }

  void _onZoektermGewijzigd() {
    // Alleen de berichtertab heeft een zoekveld; in de andere tabs is het
    // veld disabled en déclencheert dit geen herzoekronde.
    if (tabController.index != 0) return;
    _zoekTimer?.cancel();
    _zoekTimer = Timer(const Duration(milliseconds: 400), () {
      if (mounted && searchController.text.trim().isNotEmpty) {
        restartSearch();
      }
    });
  }

  @override
  void dispose() {
    _zoekTimer?.cancel();
    searchController.removeListener(_onZoektermGewijzigd);
    tabController.removeListener(_onTabChanged);
    tabController.dispose();
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChatSearchView(this);
}
