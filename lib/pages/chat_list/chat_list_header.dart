import 'package:flutter/material.dart';
import 'dart:ui';

import 'package:matrix/matrix.dart';

import 'package:flutter_svg/flutter_svg.dart';

import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat_list/chat_list.dart';
import 'package:Pulsly/pages/chat_list/client_chooser_button.dart';

import 'package:Pulsly/utils/sync_status_localization.dart';
import 'package:Pulsly/utils/room_unread_extension.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/clock_text.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import '../../widgets/matrix.dart';

class ChatListHeader extends StatelessWidget {
  final ChatListController controller;
  final bool globalSearch;

  const ChatListHeader({
    super.key,
    required this.controller,
    this.globalSearch = true,
  });

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      floating: true,
      delegate: _ChatListHeaderDelegate(
        controller: controller,
        globalSearch: globalSearch,
        topPadding: MediaQuery.of(context).padding.top,
      ),
    );
  }
}

class _ChatListHeaderDelegate extends SliverPersistentHeaderDelegate {
  final ChatListController controller;
  final bool globalSearch;
  final double topPadding;

  bool isShrink = false;

  static const double _titleHeight = 56.0;
  static const double _searchBarHeight = 48.0; // 40 + 8 padding
  static const double _tabBarHeight = 48.0;

  _ChatListHeaderDelegate({
    required this.controller,
    required this.globalSearch,
    required this.topPadding,
  });

  @override
  double get minExtent => _titleHeight + _tabBarHeight + topPadding;

  @override
  double get maxExtent => _titleHeight + _searchBarHeight + _tabBarHeight + topPadding;

  @override
  bool shouldRebuild(covariant _ChatListHeaderDelegate oldDelegate) => true;

  // Called by the SliverPersistentHeader when the delegate is disposed.
  void dispose() {}

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final client = Matrix.of(context).client;

    // 0.0 = fully collapsed, 1.0 = fully expanded
    final progress = controller.isSearchMode
        ? 1.0
        : (1.0 - (shrinkOffset / _searchBarHeight)).clamp(0.0, 1.0);

    // WhatsApp-achtige kop: groen in licht, leigrijs in donker, met witte
    // tekst en iconen. De rest van de app houdt het eigen thema.
    final headerColor = theme.chatHeaderColor;
    final headerTheme = theme.copyWith(
      iconTheme: theme.iconTheme.copyWith(color: Colors.white),
      textTheme: theme.textTheme.apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
      ),
      colorScheme: theme.colorScheme.copyWith(
        onSurface: Colors.white,
        onSurfaceVariant: Colors.white.withValues(alpha: 0.78),
        primary: Colors.white,
        primaryContainer: Colors.white.withValues(alpha: 0.18),
        surface: headerColor,
      ),
    );
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Material(
      elevation: shrinkOffset > 0 ? 4 : 0,
      surfaceTintColor: Colors.transparent,
      color: headerColor,
      child: Theme(
        data: headerTheme,
        child: Padding(
        padding: EdgeInsets.only(top: topPadding),
        child: Column(
          children: [
            SizedBox(
              height: _titleHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    // Plusly logo: turquoise icoon + tekst die de theme
                    // kleur volgt (onSurface) zodat het in dark mode wit is.
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/plusly_icon_only.svg',
                          height: 32,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Plusly',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    // Klok: alleen zichtbaar als er ruimte is naast de
                    // verbindingsstatus. De eigen widget bouwt alleen zichzelf
                    // op als de minuut verandert (niet elke seconde de hele
                    // header).
                    const ClockText(),
                    const SizedBox(width: 8),
                    if (progress == 0.0 && !controller.isSearchMode)
                      IconButton(
                        onPressed: () {
                          controller.scrollController.animateTo(
                            0,
                            duration: FluffyThemes.animationDuration,
                            curve: FluffyThemes.animationCurve,
                          );
                          controller.isSearchMode = true;
                          controller.searchFocusNode.requestFocus();
                        },
                        icon: const Icon(Icons.search),
                      ),
                    if (client.rooms.any(
                      (r) =>
                          !r.isSpace &&
                          r.membership == Membership.join &&
                          (r.isEffectivelyUnreadSync ||
                              r.markedUnread ||
                              r.notificationCount > 0),
                    ))
                      IconButton(
                        tooltip: L10n.of(context).markAllAsRead,
                        icon: const Icon(Icons.done_all),
                        onPressed: () async {
                          final l10n = L10n.of(context);
                          final messenger = ScaffoldMessenger.of(context);
                          final confirmed = await showOkCancelAlertDialog(
                            context: context,
                            title: l10n.markAllAsRead,
                            message: l10n.markAllAsReadDescription,
                            okLabel: l10n.ok,
                            cancelLabel: l10n.cancel,
                          );
                          if (confirmed != OkCancelResult.ok ||
                              !context.mounted) {
                            return;
                          }
                          final result = await showFutureLoadingDialog(
                            context: context,
                            future: () => markAllRoomsAsRead(client),
                          );
                          if (result.error == null) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(l10n.allChatsMarkedAsRead),
                              ),
                            );
                          }
                        },
                      ),
                    ClientChooserButton(controller),
                  ],
                ),
              ),
            ),

            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: progress,
                child: Opacity(
                  opacity: progress,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 16,
                      bottom: 8,
                    ),
                    child: StreamBuilder(
                      stream: client.onSyncStatus.stream,
                      builder: (context, snapshot) {
                        final status =
                            client.onSyncStatus.value ??
                            const SyncStatusUpdate(
                              SyncStatus.waitingForResponse,
                            );
                        final hide =
                            client.onSync.value != null &&
                            status.status != SyncStatus.error &&
                            client.prevBatch != null;
                        return SizedBox(
                          height: 40,
                          child: TextField(
                            controller: controller.searchController,
                            focusNode: controller.searchFocusNode,
                            textInputAction: TextInputAction.search,
                            // De AppBar-tekst is wit, maar dit veld heeft een
                            // lichte secondaryContainer-vulling. Zonder
                            // expliciete kleur erfde de getypte tekst wit en
                            // werd onleesbaar (zelfde oorzaak als het menu).
                            style: TextStyle(
                              fontSize: 14,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                            onChanged: (text) => controller.onSearchEnter(
                              text,
                              globalSearch: true,
                            ),
                            onSubmitted: (text) => controller.onSearchEnter(
                              text,
                              globalSearch: globalSearch,
                            ),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: theme.colorScheme.secondaryContainer,
                              border: OutlineInputBorder(
                                borderSide: BorderSide.none,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              hintText: hide
                                  ? L10n.of(context).searchChatsRooms
                                  : status.calcLocalizedString(context),
                              hintStyle: TextStyle(
                                fontSize: 14,
                                color: status.error != null
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.onSecondaryContainer
                                          .withValues(alpha: 0.95),
                                fontWeight: FontWeight.normal,
                              ),
                              prefixIcon: hide
                                  ? controller.isSearchMode
                                        ? IconButton(
                                            tooltip: L10n.of(context).cancel,
                                            icon: const Icon(
                                              Icons.close_outlined,
                                              size: 20,
                                            ),
                                            onPressed: controller.cancelSearch,
                                            color: theme
                                                .colorScheme
                                                .onSecondaryContainer,
                                          )
                                        : IconButton(
                                            onPressed: controller.startSearch,
                                            icon: Icon(
                                              Icons.search_outlined,
                                              size: 20,
                                              color: theme
                                                  .colorScheme
                                                  .onSecondaryContainer,
                                            ),
                                          )
                                  : Container(
                                      margin: const EdgeInsets.all(8),
                                      width: 8,
                                      height: 8,
                                      child: Center(
                                        child:
                                            CircularProgressIndicator.adaptive(
                                              constraints: const .tightFor(
                                                width: 24,
                                                height: 32,
                                              ),
                                              strokeWidth: 2,
                                              value: status.progress,
                                              valueColor: status.error != null
                                                  ? AlwaysStoppedAnimation<
                                                      Color
                                                    >(theme.colorScheme.error)
                                                  : null,
                                            ),
                                      ),
                                    ),
                              suffixIcon:
                                  controller.isSearchMode && globalSearch
                                  ? controller.isSearching
                                        ? const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 8.0,
                                              horizontal: 10,
                                            ),
                                            child: SizedBox.square(
                                              dimension: 20,
                                              child:
                                                  CircularProgressIndicator.adaptive(
                                                    strokeWidth: 2,
                                                  ),
                                            ),
                                          )
                                        : TextButton.icon(
                                            onPressed: controller.setServer,
                                            style: TextButton.styleFrom(
                                              foregroundColor: theme
                                                  .colorScheme
                                                  .onSecondaryContainer,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                              ),
                                              textStyle: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 14,
                                            ),
                                            label: Text(
                                              controller.searchServer ??
                                                  Matrix.of(
                                                    context,
                                                  ).client.homeserver!.host,
                                              maxLines: 2,
                                            ),
                                          )
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),

            // Tab Bar with 4 tabs
            SizedBox(
              height: _tabBarHeight,
              child: _buildTabBar(context, theme),
            ),
          ],
        ),
      ),
        ),
      ),
    ),
  );
}

Widget _buildTabBar(BuildContext context, ThemeData theme) {
    final client = Matrix.of(context).client;
    // Op mobiel is de header groen en de AppBar-tekst licht; in kolommodus
    // ligt de header op surface en is de tekst donker. Gebruik dezelfde
    // voorgrondkleur als de AppBar voor de inactieve tabbladen; onSurface op
    // 60% was op de groene header vrijwel onleesbaar.
    final headerForeground =
        theme.appBarTheme.foregroundColor ?? theme.colorScheme.onSurface;
    final unreadCount = client.rooms
        .where((r) => r.isEffectivelyUnreadSync)
        .length;
    final filters = [
      ActiveFilter.allChats,
      ActiveFilter.unread,
      ActiveFilter.groups,
      ActiveFilter.pinned,
      ActiveFilter.favorites,
    ];
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor,
            width: 1,
          ),
        ),
      ),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          // Rebuild to update fade indicator on scroll.
          // We avoid setState because this is a StatelessWidget; instead,
          // the fade is driven by ShaderMask + LinearGradient which
          // depends on the ScrollController offset.
          return false;
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            return ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  const Color(0xFFFFFFFF),
                  const Color(0xFFFFFFFF),
                  const Color(0x00FFFFFF),
                ],
                stops: const [0.0, 0.85, 1.0],
              ).createShader(bounds),
              blendMode: BlendMode.dstIn,
              child: SingleChildScrollView(
                controller: controller.tabScrollController,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filters.map((filter) {
                    final isActive = controller.activeFilter == filter;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: InkWell(
                        onTap: () => controller.setActiveFilter(filter),
                        borderRadius: BorderRadius.circular(99),
                        overlayColor: WidgetStateProperty.resolveWith((states) {
                          if (states.contains(WidgetState.pressed)) {
                            return theme.colorScheme.primary.withValues(alpha: 0.12);
                          }
                          if (states.contains(WidgetState.hovered)) {
                            return theme.colorScheme.primary.withValues(alpha: 0.08);
                          }
                          return Colors.transparent;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isActive
                                ? theme.colorScheme.primaryContainer
                                : headerForeground.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  filter.toLocalizedString(context),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isActive
                                        ? theme.colorScheme.onPrimaryContainer
                                        : headerForeground,
                                  ),
                                ),
                                if (filter == ActiveFilter.unread &&
                                    unreadCount > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.whatsAppBadgeColor,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      '$unreadCount',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0B141A),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Klok in de kop van de chatlijst.
///
/// Werkt met een eigen timer en bouwt alleen zichzelf op als de weergegeven
/// minuut verandert — de rest van de header blijft onaangeroerd.

