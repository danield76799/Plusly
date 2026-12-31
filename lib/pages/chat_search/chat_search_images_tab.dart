import 'package:flutter/material.dart';

import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat/events/video_player.dart';
import 'package:Pulsly/pages/image_viewer/image_viewer.dart';
import 'package:Pulsly/widgets/mxc_image.dart';

class ChatSearchImagesTab extends StatelessWidget {
  final Room room;
  final List<Event> events;
  final void Function() onStartSearch;
  final bool endReached;
  final bool isLoading;
  final DateTime? searchedUntil;

  const ChatSearchImagesTab({
    required this.room,
    required this.events,
    required this.onStartSearch,
    required this.endReached,
    required this.isLoading,
    required this.searchedUntil,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius / 2);
    final theme = Theme.of(context);
    final l10n = L10n.of(context);

    if (events.isEmpty && !isLoading) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.photo_outlined, size: 64),
          const SizedBox(height: 8),
          Text(l10n.nothingFound),
        ],
      );
    }

    final eventsByMonth = <DateTime, List<Event>>{};
    final seenIds = <String>{};
    for (final event in events) {
      if (!seenIds.add(event.eventId)) continue;
      final month = DateTime(
        event.originServerTs.year,
        event.originServerTs.month,
      );
      (eventsByMonth[month] ??= []).add(event);
    }
    final eventsByMonthList = eventsByMonth.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    for (final entry in eventsByMonthList) {
      entry.value.sort((a, b) => b.originServerTs.compareTo(a.originServerTs));
    }

    const padding = 8.0;
    final crossAxisCount = AppSettings.galleryColumns.value;
    final thumbnailSize = AppSettings.galleryThumbnailSize.value.toDouble();
    final localeCode = Localizations.localeOf(context).languageCode;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (!isLoading &&
            !endReached &&
            notification.metrics.extentAfter < 400) {
          onStartSearch();
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
        for (final entry in eventsByMonthList) ...[
          SliverToBoxAdapter(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Container(height: 1, color: theme.dividerColor),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Text(
                        DateFormat.yMMMM(localeCode).format(entry.key),
                        style: theme.textTheme.labelSmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Expanded(
                      child: Container(height: 1, color: theme.dividerColor),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(padding),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: padding,
                crossAxisSpacing: padding,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final event = entry.value[index];
                  if (event.messageType == MessageTypes.Video) {
                    return Material(
                      clipBehavior: Clip.hardEdge,
                      borderRadius: borderRadius,
                      child: EventVideoPlayer(
                        event,
                        theme.colorScheme.onSurface,
                        theme.colorScheme.primary,
                      ),
                    );
                  }
                  return InkWell(
                    onTap: () => showDialog(
                      context: context,
                      useRootNavigator: false,
                      builder: (_) =>
                          ImageViewer(event, outerContext: context),
                    ),
                    borderRadius: borderRadius,
                    child: Material(
                      clipBehavior: Clip.hardEdge,
                      borderRadius: borderRadius,
                      child: MxcImage(
                        event: event,
                        width: thumbnailSize,
                        height: thumbnailSize,
                        fit: BoxFit.cover,
                        animated: false,
                        isThumbnail: true,
                        cacheKey:
                            '${event.eventId}_thumb_${thumbnailSize.toInt()}',
                      ),
                    ),
                  );
                },
                childCount: entry.value.length,
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: isLoading
              ? const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Center(
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                  ),
                )
              : endReached
              ? const SizedBox.shrink()
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        foregroundColor: theme.colorScheme.onSurface,
                      ),
                      onPressed: onStartSearch,
                      icon: const Icon(Icons.arrow_downward_outlined),
                      label: Text(l10n.searchMore),
                    ),
                  ),
                ),
        ),
      ],
      ),
    );
  }
}
