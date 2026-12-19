import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

import 'package:Pulsly/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';

/// Houdt de scroll-status en de drijvende datum-chip van de chat bij.
///
/// Deze logica stond eerder midden in `ChatController`; door hem hier onder
/// te brengen blijft de controller kleiner en is de berekening van de
/// zichtbare datum los te lezen en te testen.
class ChatScrollDateController {
  ChatScrollDateController({
    required this.scrollController,
    required this.scrolledUp,
    required this.floatingDate,
    required this.onReachedTop,
    required this.currentTimeline,
    required this.showThreadRoots,
    required this.inThread,
  });

  final AutoScrollController scrollController;
  final ValueNotifier<bool> scrolledUp;
  final ValueNotifier<DateTime?> floatingDate;
  final VoidCallback onReachedTop;
  final Timeline? Function() currentTimeline;
  final bool Function() showThreadRoots;
  final bool Function() inThread;

  int? _floatingDateEventIndex;
  bool _disposed = false;

  /// Aangeroepen bij iedere scrollwijziging en na het laden van nieuwe events.
  void update() {
    if (_disposed) return;
    if (!scrollController.hasClients) return;
    if (scrollController.position.pixels > 0 && !scrolledUp.value) {
      scrolledUp.value = true;
    } else if (scrollController.position.pixels <= 0 && scrolledUp.value) {
      scrolledUp.value = false;
      onReachedTop();
    }
    _updateFloatingDateIndicator();
  }

  /// Bereken de dag voor de drijvende datum-chip.
  ///
  /// Werkt op de GEFILTERDE lijst (dus hetzelfde beeld als de SliverList) en
  /// hergebruikt de AutoScrollTag-caches zodat we geen item-extents hoeven te
  /// raden: voor elke zichtbare event kunnen we de gerenderde RenderBox
  /// bevragen en checken of hij met de viewport-snede overlap heeft.
  void _updateFloatingDateIndicator() {
    final tl = currentTimeline();
    if (tl == null || _disposed) return;
    if (!scrollController.hasClients) return;
    final position = scrollController.position;
    if (!position.hasPixels) {
      clear();
      return;
    }

    // Bovenaan (nieuwste berichten) is er niets te indiceren.
    if (position.pixels <= position.minScrollExtent) {
      clear();
      return;
    }

    final events = showThreadRoots()
        ? tl.events.filterThreadRoots().filterByVisibleInGui()
        : tl.events.filterByThreaded(inThread()).filterByVisibleInGui();
    if (events.length < 2) {
      clear();
      return;
    }

    final eventsKeyMap = <String, int>{};
    for (var i = 0; i < events.length; i++) {
      eventsKeyMap[events[i].eventId] = i;
    }

    // Snel pad: de vorige index werkt nog, dus bewaar die.
    final cachedIndex = _floatingDateEventIndex;
    if (cachedIndex != null &&
        cachedIndex < events.length &&
        _isEventVisibleInScroll(events[cachedIndex].eventId, eventsKeyMap)) {
      _applyFloatingDate(events[cachedIndex].originServerTs);
      return;
    }

    for (var i = 0; i < events.length; i++) {
      if (!_isEventVisibleInScroll(events[i].eventId, eventsKeyMap)) continue;
      _floatingDateEventIndex = i;
      _applyFloatingDate(events[i].originServerTs);
      return;
    }
    clear();
  }

  bool _isEventVisibleInScroll(String eventId, Map<String, int> eventsKeyMap) {
    final eventIndex = eventsKeyMap[eventId];
    if (eventIndex == null) return false;
    // AutoScrollTag index == eventIndex (vóór findChildIndexCallback de +1
    // voor de "typen"-regel toepast). Zie comment daar.
    final tagState = scrollController.tagMap[eventIndex];
    final tagContext = tagState?.context;
    if (tagContext == null) return false;
    final renderBox = tagContext.findRenderObject() as RenderBox?; // ignore: avoid_as
    if (renderBox == null || !renderBox.attached) return false;
    final scrollRenderBox =
        scrollController.position.context.storageContext.findRenderObject()
            as RenderBox?; // ignore: avoid_as
    if (scrollRenderBox == null) return false;
    final viewportTop = scrollRenderBox.localToGlobal(Offset.zero).dy;
    final viewportBottom =
        viewportTop + scrollController.position.viewportDimension;
    final widgetTop = renderBox.localToGlobal(Offset.zero).dy;
    final widgetBottom = widgetTop + renderBox.size.height;
    return widgetBottom > viewportTop && widgetTop < viewportBottom;
  }

  void _applyFloatingDate(DateTime date) {
    if (floatingDate.value != date) {
      floatingDate.value = date;
    }
  }

  void clear() {
    _floatingDateEventIndex = null;
    if (floatingDate.value != null) {
      floatingDate.value = null;
    }
  }

  void dispose() {
    _disposed = true;
    clear();
  }
}
