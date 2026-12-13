import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/report_content.dart';
import 'package:Pulsly/pages/chat_list/chat_list_item.dart';
import 'package:Pulsly/pages/profile/profile.dart';
import 'package:Pulsly/utils/date_time_extension.dart';
import 'package:Pulsly/utils/stream_extension.dart';
import 'package:Pulsly/utils/url_launcher.dart';
import 'package:Pulsly/widgets/avatar.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import 'package:Pulsly/widgets/layouts/max_width_body.dart';
import 'package:Pulsly/widgets/list_divider.dart';
import 'package:Pulsly/widgets/matrix.dart';
import 'package:Pulsly/widgets/mxc_image.dart';
import 'package:Pulsly/widgets/mxc_image_viewer.dart';
import 'package:Pulsly/widgets/presence_builder.dart';
import 'package:Pulsly/widgets/rich_presence_card.dart';

class ProfileView extends StatelessWidget {
  final ProfileController controller;

  const ProfileView(this.controller, {super.key});

  Widget _buildActionButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool destructive = false,
  }) {
    var style = ElevatedButton.styleFrom(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConfig.borderRadius - 4),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12),
    );

    if (destructive) {
      style = style.copyWith(
        backgroundColor: WidgetStateProperty.all(
          Theme.of(context).colorScheme.errorContainer,
        ),
        foregroundColor: WidgetStateProperty.all(
          Theme.of(context).colorScheme.onErrorContainer,
        ),
      );
    }

    return Expanded(
      child: ElevatedButton(
        onPressed: onPressed,
        style: style,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon),
            const SizedBox(height: 4),
            Text(label, textScaler: const TextScaler.linear(0.8)),
          ],
        ),
      ),
    );
  }

  Widget _buildMutualChatList({
    required BuildContext context,
    required String userId,
  }) {
    final client = Matrix.of(context).client;

    return StreamBuilder(
      key: ValueKey(userId),
      stream: client.onSync.stream
          .where((s) => s.hasRoomUpdate)
          .rateLimit(const Duration(seconds: 1)),
      builder: (context, _) {
        return ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          scrollDirection: Axis.vertical,
          shrinkWrap: true,
          itemCount: controller.mutualRooms.length,
          itemBuilder: (BuildContext context, int i) {
            final room = controller.mutualRooms[i];
            return ChatListItem(
              room,
              key: Key('mutual_chat_list_item_${room.id}'),
              // filter: filter,
              onTap: () => controller.onChatTap(room),
            );
          },
        );
      },
    );
  }

  Widget _buildBannerPlaceholder(BuildContext context) {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConfig.borderRadius),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = controller.widget.profile;
    final client = Matrix.of(context).client;
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);
    final displayname =
        profile.displayName ??
        profile.userId.localpart ??
        L10n.of(context).user;
    final theme = Theme.of(context);
    final avatar = profile.avatarUrl;

    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackButton(onPressed: Navigator.of(context).pop),
        ),
        title: Text(displayname),
      ),
      body: MaxWidthBody(
        withoutVerticalPadding: true,
        withoutVisibleBorder: true,
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            Padding(
              padding: const .all(8),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Banner image (background layer) - fills entire Stack height
                  if (controller.bannerUrl != null)
                    Positioned.fill(
                      child: MxcImage(
                        uri: controller.bannerUrl,
                        fit: BoxFit.cover,
                        isThumbnail: false,
                        borderRadius: BorderRadius.circular(
                          AppConfig.borderRadius,
                        ),
                        placeholder: _buildBannerPlaceholder,
                      ),
                    )
                  else
                    Positioned.fill(child: _buildBannerPlaceholder(context)),

                  Padding(
                    padding: const .all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PresenceBuilder(
                          userId: profile.userId,
                          client: Matrix.of(context).client,
                          builder: (context, presence) {
                            if (presence == null) {
                              return const SizedBox.shrink();
                            }
                            final statusMsg = presence.statusMsg;
                            final lastActiveTimestamp =
                                presence.lastActiveTimestamp;
                            final presenceText =
                                presence.currentlyActive == true
                                ? L10n.of(context).currentlyActive
                                : lastActiveTimestamp != null
                                ? L10n.of(context).lastActiveAgo(
                                    lastActiveTimestamp.localizedTimeShort(
                                      context,
                                    ),
                                  )
                                : null;
                            return SingleChildScrollView(
                              child: Column(
                                spacing: 4,
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: Avatar(
                                      mxContent: avatar,
                                      name: displayname,
                                      size: Avatar.defaultSize * 2,
                                      onTap: avatar != null
                                          ? () => showDialog(
                                              context: context,
                                              useRootNavigator: false,
                                              builder: (_) =>
                                                  MxcImageViewer(avatar),
                                            )
                                          : null,
                                    ),
                                  ),
                                  Center(
                                    child: Material(
                                      color: controller.bannerUrl != null
                                          ? theme.colorScheme.surface.withAlpha(
                                              127,
                                            )
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(24),
                                      clipBehavior: Clip.hardEdge,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          displayname,
                                          textAlign: TextAlign.center,
                                          textScaler: const TextScaler.linear(
                                            1.67,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Center(
                                    child: Material(
                                      color: controller.bannerUrl != null
                                          ? theme.colorScheme.surface.withAlpha(
                                              127,
                                            )
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(24),
                                      clipBehavior: Clip.hardEdge,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 2,
                                        ),
                                        child: Text(
                                          profile.userId,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: theme.colorScheme.secondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (presenceText != null)
                                    Center(
                                      child: Material(
                                        color: controller.bannerUrl != null
                                            ? theme.colorScheme.surface
                                                  .withAlpha(127)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(24),
                                        clipBehavior: Clip.hardEdge,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 2,
                                          ),
                                          child: Text(
                                            presenceText,
                                            style: const TextStyle(
                                              fontSize: 10,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (statusMsg != null)
                                    Center(
                                      child: Material(
                                        color: controller.bannerUrl != null
                                            ? theme.colorScheme.surface
                                                  .withAlpha(127)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(24),
                                        clipBehavior: Clip.hardEdge,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 2,
                                          ),
                                          child: SelectableLinkify(
                                            text: statusMsg,
                                            textScaleFactor:
                                                MediaQuery.textScalerOf(
                                                  context,
                                                ).scale(1),
                                            textAlign: TextAlign.center,
                                            options: const LinkifyOptions(
                                              humanize: false,
                                            ),
                                            linkStyle: TextStyle(
                                              color: theme.colorScheme.primary,
                                              decoration:
                                                  TextDecoration.underline,
                                              decorationColor:
                                                  theme.colorScheme.primary,
                                            ),
                                            onOpen: (url) => UrlLauncher(
                                              context,
                                              url.url,
                                            ).launchUrl(),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            return ConstrainedBox(
                              constraints: constraints,
                              child: Row(
                                mainAxisSize: MainAxisSize.max,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                spacing: 5,
                                children: [
                                  if (client.userID != profile.userId) ...[
                                    _buildActionButton(
                                      context: context,
                                      icon: Icons.chat_bubble_outline,
                                      label: L10n.of(context).chat,
                                      onPressed: () async {
                                        final router = GoRouter.of(context);
                                        final roomIdResult =
                                            await showFutureLoadingDialog(
                                              context: context,
                                              future: () =>
                                                  client.startDirectChat(
                                                    profile.userId,
                                                  ),
                                            );
                                        final roomId = roomIdResult.result;
                                        if (roomId == null) return;
                                        if (context.mounted) {
                                          Navigator.of(context).pop();
                                        }
                                        router.go('/rooms/$roomId');
                                      },
                                    ),
                                    if (controller.showCallButton)
                                      _buildActionButton(
                                        context: context,
                                        icon: Icons.call,
                                        label: L10n.of(context).callAction,
                                        onPressed: () {
                                          controller.onCallTap();
                                        },
                                      ),
                                    _buildActionButton(
                                      context: context,
                                      icon: Icons.outlined_flag,
                                      label: L10n.of(context).reportUser,
                                      onPressed: () {
                                        final ctx = controller.context;
                                        String? roomId;
                                        String? eventId;
                                        for (final room in client.rooms) {
                                          final member = room.getState(
                                            EventTypes.RoomMember,
                                            profile.userId,
                                          );
                                          // De SDK bewaart hier soms een
                                          // ingekort event zonder id; alleen
                                          // een volledig Event heeft een
                                          // eventId om te rapporteren.
                                          if (member is Event) {
                                            roomId = room.id;
                                            eventId = member.eventId;
                                            break;
                                          }
                                        }
                                        if (roomId == null || eventId == null) {
                                          ScaffoldMessenger.of(ctx).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                L10n.of(ctx).nothingFound,
                                              ),
                                            ),
                                          );
                                          return;
                                        }
                                        showReportFlow(
                                          ctx,
                                          roomId: roomId,
                                          eventId: eventId,
                                          title: L10n.of(ctx).reportUser,
                                        );
                                      },
                                    ),
                                    _buildActionButton(
                                      context: context,
                                      icon: Icons.block,
                                      label: L10n.of(context).ignoreUser,
                                      destructive: true,
                                      onPressed: () async {
                                        final router = GoRouter.of(context);
                                        if (context.mounted) {
                                          Navigator.of(context).pop();
                                        }
                                        router.go(
                                          '/rooms/settings/security/ignorelist',
                                          extra: profile.userId,
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const .symmetric(horizontal: 8),
              child: Column(
                mainAxisSize: .max,
                children: [
                  if (controller.richPresenceData != null)
                    RichPresenceContent(
                      richPresenceData: controller.richPresenceData!,
                    ),
                  Material(
                    clipBehavior: .hardEdge,
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: borderRadius,
                    child: Column(
                      children: [
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.primary,
                            child: Icon(
                              Icons.alternate_email,
                              color: theme.colorScheme.onPrimary,
                            ),
                          ),
                          trailing: const Icon(Icons.copy),
                          title: Text(profile.userId),
                          subtitle: Text(L10n.of(context).matrixId),
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: profile.userId),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  L10n.of(context).copiedToClipboard,
                                ),
                              ),
                            );
                          },
                        ),
                        if (controller.about != null &&
                            controller.about!.isNotEmpty) ...[
                          const ListDivider(),
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: theme.colorScheme.secondary,
                              child: Icon(
                                Icons.wysiwyg,
                                color: theme.colorScheme.onSecondary,
                              ),
                            ),
                            title: Linkify(
                              text: controller.about!,
                              textScaleFactor: MediaQuery.textScalerOf(
                                context,
                              ).scale(1),
                              style: const TextStyle(fontSize: 16),
                              options: const LinkifyOptions(humanize: false),
                              linkStyle: TextStyle(
                                color: theme.colorScheme.secondary,
                                decoration: TextDecoration.underline,
                                decorationColor: theme.colorScheme.secondary,
                              ),
                              onOpen: (link) => UrlLauncher(
                                context,
                                link.url,
                                link.text,
                              ).launchUrl(),
                            ),
                            subtitle: Text(L10n.of(context).aboutUser),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (profile.userId != client.userID &&
                      !controller.isQueryingMutualRooms &&
                      controller.mutualRooms.isNotEmpty)
                    Material(
                      clipBehavior: .hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              L10n.of(context).mutualRooms,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          _buildMutualChatList(
                            context: context,
                            userId: profile.userId,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
