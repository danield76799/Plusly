import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat/chat.dart';
import 'package:Pulsly/pages/chat/events/date_separator.dart';
import 'package:Pulsly/pages/chat/events/message.dart';
import 'package:Pulsly/pages/chat/events/unread_separator.dart';
import 'package:Pulsly/pages/chat/seen_by_row.dart';
import 'package:Pulsly/pages/chat/typing_indicators.dart';
import 'package:Pulsly/utils/date_time_extension.dart';
import 'package:Pulsly/widgets/chat_background.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/room_status_extension.dart';

class ChatEventList extends StatelessWidget {
  final ChatController controller;
  final bool showThreadRoots;

  const ChatEventList({
    super.key,
    required this.controller,
    this.showThreadRoots = false,
  });

  @override
  Widget build(BuildContext context) {
    final timeline = controller.timeline;

    if (timeline == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }

    final theme = Theme.of(context);

    final colors = [theme.secondaryBubbleColor, theme.bubbleColor];

    final latestReadEvent = controller.room.getLatestReadMessage(timeline);

    final horizontalPadding = FluffyThemes.isColumnMode(context) ? 8.0 : 0.0;

    var events = timeline.events;

    if (showThreadRoots) {
      events = events.filterThreadRoots();
    } else {
      events = events.filterByThreaded(controller.thread != null);
    }

    events = events.filterByVisibleInGui();

    Logs().d('[EchoDiag-UI] ChatEventList.build — filtered events.length=${events.length}, raw=${timeline.events.length}, firstId=${events.firstOrNull?.eventId ?? events.firstOrNull?.transactionId ?? "null"}, lastId=${events.lastOrNull?.eventId ?? events.lastOrNull?.transactionId ?? "null"}');

    final threads = controller.room.threads;

    final thisEventsKeyMap = <String, int>{};
    for (var i = 0; i < events.length; i++) {
      thisEventsKeyMap[events[i].eventId] = i;
    }

    final hasWallpaper = hasChatBackground(controller.room.id);

    final latestReadEventIndex = latestReadEvent != null
        ? (thisEventsKeyMap[latestReadEvent] ?? -1)
        : -1;

    // Waar de ongelezen-scheiding hoort: boven het eerste bericht dat je bij
    // het openen nog niet gezien had. Dat is het bericht ná het leespunt, en
    // in een nieuwste-eerst lijst is dat één index lager.
    final dividerEventId = controller.unreadDividerEventId;
    final dividerIndex = dividerEventId == null
        ? -1
        : (thisEventsKeyMap[dividerEventId] ?? -1);
    // Het AANTAL is een snapshot (zie _tryLoadTimeline): het staat vast zodra
    // je de chat opent. Nieuwe berichten die binnenkomen terwijl je in de chat
    // zit verhogen de teller niet meer — anders verscheen er "1 ongelezen
    // bericht" terwijl je dat bericht al las.
    final unreadCount = controller.unreadCountNotifier.value;

    final selectedEvents = controller.selectedEvents;
    final hasSelection = selectedEvents.isNotEmpty;
    final singleSelectedEventId =
        selectedEvents.length == 1 ? selectedEvents.first.eventId : null;
    final selectedEventIds = hasSelection
        ? {for (final e in selectedEvents) e.eventId}
        : const <String>{};
    final enableGradient = AppSettings.enableGradient.value;
    final messageLayout = switch (AppSettings.messageStyle.value) {
      'bubbles_legacy' => MessageLayout.bubblesLegacy,
      'modern' => MessageLayout.modern,
      _ => MessageLayout.bubbles,
    };

    return CustomScrollView(
      controller: controller.scrollController,
      reverse: true,
      keyboardDismissBehavior: PlatformInfos.isIOS
          ? ScrollViewKeyboardDismissBehavior.onDrag
          : ScrollViewKeyboardDismissBehavior.manual,
      slivers: [
        // SeenByRow + dynamic bottom spacer that adjusts to the input bar height.
        // Because the list is reverse: true, this first sliver sits at
        // the visual bottom (just above the floating input bar).
        SliverToBoxAdapter(
          child: ValueListenableBuilder<double>(
            valueListenable: controller.inputBarHeight,
            child: SeenByRow(controller),
            builder: (context, height, seenByRow) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                seenByRow!,
                SizedBox(height: height + 8),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.only(
            top: AppSettings.enableChatFrostedGlass.value
                ? MediaQuery.of(context).padding.top + 16
                : 16,
            left: horizontalPadding,
            right: horizontalPadding,
          ),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (BuildContext context, int i) {
                // [EchoDiag-Render] Trace which events the SliverList actually
                // builds. First item (i=1 after the typing/loadmore row) and
                // last item (i=events.length) are the boundary cases that
                // matter for "user can see their own message".
                if (i == 1 || i == events.length) {
                  final eventIdx = i - 1; // events[0]..events[events.length-1]
                  if (eventIdx >= 0 && eventIdx < events.length) {
                    final ev = events[eventIdx];
                    Logs().d('[EchoDiag-Render] SliverList builds i=$i → events[$eventIdx] id=${ev.eventId} txid=${ev.transactionId} type=${ev.type} sender=${ev.senderId}');
                  }
                }
                if (i == 0) {
                  // Typing indicator hoort óók zichtbaar te zijn als er een
                  // 'laad nieuwere berichten'-knop staat; voorheen verving die
                  // knop het indicator-widget volledig.
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TypingIndicators(controller),
                      if (timeline.canRequestFuture)
                        Center(
                          child: ElevatedButton(
                            onPressed: controller.requestFuture,
                            child: timeline.isRequestingFuture
                                ? const LinearProgressIndicator()
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.arrow_downward),
                                      const SizedBox(width: 5),
                                      Text(L10n.of(context).loadMore),
                                    ],
                                  ),
                          ),
                        ),
                    ],
                  );
                }

                if (i == events.length + 1) {
                  // Auto-request history when within 50 events of the top,
                  // matching FluffyChat behaviour — no "Load More" button needed.
                  if (timeline.canRequestHistory && !timeline.isRequestingHistory) {
                    final visibleIndex = events.lastIndexWhere(
                      (event) => event.isVisibleInGui,
                    );
                    if (visibleIndex > events.length - 50) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (controller.mounted) controller.requestHistory();
                      });
                    }
                  }
                  if (timeline.isRequestingHistory) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.only(top: 16.0),
                        child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                }
                i--;

                final event = events[i];
                final animateIn =
                    controller.animateInEventId == event.eventId ||
                    (event.transactionId != null &&
                        controller.animateInEventId == event.transactionId);

                final thread = threads.containsKey(event.eventId)
                    ? threads[event.eventId]
                    : null;

                final messageWidget = AutoScrollTag(
                  key: ValueKey(event.transactionId ?? event.eventId),
                  index: i,
                  controller: controller.scrollController,
                  child: Padding(
                    padding: EdgeInsets.only(
                      // WhatsApp-groepering: berichten van dezelfde afzender
                      // staan vrijwel tegen elkaar (1 px), zodat het blok als
                      // één geheel leest. Tussen verschillende afzenders zit
                      // een iets ruimere, maar nog altijd compacte 8 px — dat
                      // is wat WhatsApp gebruikt.
                      bottom: (i > 0 && events[i - 1].senderId == event.senderId)
                          ? 1.0
                          : 8.0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // WhatsApp-achtige datum-scheiding: een pil met
                        // "Vandaag"/"Gisteren"/datum tussen twee dagen.
                        if (_needsDateSeparator(events, i))
                          DateSeparator(timestamp: event.originServerTs),
                        // Scheiding tussen gelezen en ongelezen berichten:
                        // "N ongelezen berichten". Staat boven het eerste
                        // bericht dat je bij het openen nog niet had gezien.
                        if (unreadCount > 0 && i == dividerIndex - 1)
                          UnreadSeparator(count: unreadCount),
                        Message(
                      event,
                      animateIn: animateIn,
                      thread: thread,
                      singleSelected: singleSelectedEventId == event.eventId,
                      onSwipe: (Event e) => controller.replyAction(replyTo: e),
                      hasBeenRead:
                          latestReadEventIndex != -1 && latestReadEventIndex <= i,
                      readReceipts: event.receipts.toList(),
                      onInfoTab: controller.showEventInfo,
                      onMention: () => controller.sendController.text +=
                          '${event.senderFromMemoryOrFallback.mention} ',
                      highlightMarker:
                          controller.scrollToEventIdMarker == event.eventId,
                      onSelect: controller.onSelectMessage,
                      scrollToEventId: (String eventId) =>
                          controller.scrollToEventId(
                            eventId,
                            position: AutoScrollPosition.end,
                          ),
                      longPressSelect: hasSelection,
                      selected: hasSelection &&
                          selectedEventIds.contains(event.eventId),
                      timeline: timeline,
                      displayReadMarker:
                          i > 0 && controller.readMarkerEventId == event.eventId,
                      nextEvent: i + 1 < events.length ? events[i + 1] : null,
                      previousEvent: i > 0 ? events[i - 1] : null,
                      wallpaperMode: hasWallpaper,
                      colors: colors,
                      gradient: enableGradient,
                      chatController: controller,
                      layout: messageLayout,
                    ),
                      ],
                    ),
                  ),
                );

                return messageWidget;
              },
              childCount: events.length + 2,
              findChildIndexCallback: (key) =>
                  controller.findChildIndexCallback(key, thisEventsKeyMap),
            ),
          ),
        ),
      ],
    );
  }

  /// Moet er een datum-scheiding boven dit bericht?
  ///
  /// In de omgekeerde lijst is `events[0]` het nieuwste bericht (onderaan) en
  /// `events[index + 1]` het oudere bericht erboven. Een scheiding hoort boven
  /// het oudste bericht van de lijst én wanneer dit bericht op een andere dag
  /// valt dan het oudere bericht erboven.
  static bool _needsDateSeparator(List<Event> events, int index) {
    if (index >= events.length - 1) return true;
    final older = events[index + 1];
    final current = events[index];
    return !older.originServerTs.isSameDay(current.originServerTs);
  }
}
