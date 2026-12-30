import 'dart:async';

import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/app_badge_service.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/adaptive_bottom_sheet.dart';
import 'package:Pulsly/utils/room_unread_extension.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/emoji_picker.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import 'package:Pulsly/widgets/layouts/max_width_body.dart';
import 'package:Pulsly/widgets/list_divider.dart';
import 'package:Pulsly/widgets/matrix.dart';
import 'package:Pulsly/widgets/settings_switch_list_tile.dart';
import 'settings_chat.dart';

class SettingsChatView extends StatelessWidget {
  final SettingsChatController controller;
  const SettingsChatView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.of(context).chat),
        automaticallyImplyLeading: !FluffyThemes.isColumnMode(context),
        centerTitle: FluffyThemes.isColumnMode(context),
      ),
      body: ListTileTheme(
        iconColor: theme.textTheme.bodyLarge!.color,
        child: MaxWidthBody(
          child: Padding(
            padding: const .symmetric(horizontal: 8),
            child: Column(
              children: [
                Material(
                  clipBehavior: .hardEdge,
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: borderRadius,
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(
                          L10n.of(context).chat,
                          style: TextStyle(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).doubleTapToReact,
                        subtitle: L10n.of(context).doubleTapToReactDescription,
                        setting: AppSettings.doubleTapToReact,
                        onChanged: (_) => controller.updateState(),
                      ),
                      if (AppSettings.doubleTapToReact.value)
                        ListTile(
                          title: Text(L10n.of(context).doubleTapReaction),
                          trailing: Text(
                            AppSettings.doubleTapReaction.value,
                            style: const TextStyle(fontSize: 24),
                          ),
                          onTap: () async {
                            final emoji = await showAdaptiveBottomSheet<String>(
                              context: context,
                              builder: (context) => Scaffold(
                                appBar: AppBar(
                                  title: Text(L10n.of(context).doubleTapReaction),
                                  leading: CloseButton(
                                    onPressed: () => Navigator.of(context).pop(null),
                                  ),
                                ),
                                body: SizedBox(
                                  height: double.infinity,
                                  child: MatrixEmojiPicker(
                                    onEmojiSelected: (_, emoji) =>
                                        Navigator.of(context).pop(
                                          emoji.customData ?? emoji.standardEmoji!.char,
                                        ),
                                    onBackspacePressed: () {},
                                  ),
                                ),
                              ),
                            );
                            if (emoji != null) {
                              await AppSettings.doubleTapReaction.setItem(emoji);
                              controller.updateState();
                            }
                          },
                        ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).formattedMessages,
                        subtitle: L10n.of(context).formattedMessagesDescription,
                        setting: AppSettings.renderHtml,
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).hideMemberChangesInPublicChats,
                        subtitle: L10n.of(
                          context,
                        ).hideMemberChangesInPublicChatsBody,
                        setting: AppSettings.hideMemberChangesInPublicChats,
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).hideRedactedMessages,
                        subtitle: L10n.of(context).hideRedactedMessagesBody,
                        setting: AppSettings.hideRedactedEvents,
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).showAppBadge,
                        subtitle: L10n.of(context).showAppBadgeDescription,
                        setting: AppSettings.showAppBadge,
                        onChanged: (value) {
                          unawaited(
                            AppBadgeService.instance.setEnabled(
                              value,
                              Matrix.of(context).client,
                            ),
                          );
                        },
                      ),
                      const ListDivider(),
                      ListTile(
                        title: Text(L10n.of(context).markAllAsRead),
                        subtitle: Text(
                          L10n.of(context).markAllAsReadDescription,
                        ),
                        trailing: const Icon(Icons.done_all),
                        onTap: () async {
                          final client = Matrix.of(context).client;
                          final l10n = L10n.of(context);
                          final messenger = ScaffoldMessenger.of(context);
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
                      const ListDivider(),
                      ListTile(
                        title: Text(L10n.of(context).acceptAllInvites),
                        subtitle: Text(
                          L10n.of(context).acceptAllInvitesDescription,
                        ),
                        trailing: const Icon(Icons.group_add_outlined),
                        onTap: () async {
                          final client = Matrix.of(context).client;
                          final l10n = L10n.of(context);
                          final messenger = ScaffoldMessenger.of(context);
                          final inviteCount = client.rooms
                              .where((r) => r.membership == Membership.invite)
                              .length;
                          if (inviteCount == 0) {
                            messenger.showSnackBar(
                              SnackBar(content: Text(l10n.noPendingInvites)),
                            );
                            return;
                          }
                          final confirmed = await showOkCancelAlertDialog(
                            context: context,
                            title: l10n.acceptAllInvites,
                            message: l10n.acceptAllInvitesConfirm(inviteCount),
                            okLabel: l10n.ok,
                            cancelLabel: l10n.cancel,
                          );
                          if (confirmed != OkCancelResult.ok ||
                              !context.mounted) {
                            return;
                          }
                          final result = await showFutureLoadingDialog<int>(
                            context: context,
                            future: () => acceptAllInvites(client),
                          );
                          if (result.error == null) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  l10n.invitesAccepted(
                                    result.result ?? inviteCount,
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).autoLoadMedia,
                        subtitle: L10n.of(context).autoLoadMediaLong,
                        setting: AppSettings.autoLoadMedia,
                      ),
                      if (PlatformInfos.isMobile) ...[
                        const ListDivider(),
                        SettingsSwitchListTile.adaptive(
                          title: L10n.of(context).showCameraButton,
                          subtitle: L10n.of(context).showCameraButtonDesc,
                          setting: AppSettings.showCameraButton,
                        ),
                        const ListDivider(),
                        SettingsSwitchListTile.adaptive(
                          title: L10n.of(context).showVoiceMessageButton,
                          subtitle: L10n.of(
                            context,
                          ).showVoiceMessageButtonDescription,
                          setting: AppSettings.showVoiceMessageButton,
                        ),
                      ],
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(
                          context,
                        ).hideInvalidOrUnknownMessageFormats,
                        setting: AppSettings.hideUnknownEvents,
                      ),
                      const ListDivider(),
                      if (PlatformInfos.isMobile) ...[
                        SettingsSwitchListTile.adaptive(
                          title: L10n.of(context).autoplayImages,
                          setting: AppSettings.autoplayImages,
                        ),
                        const ListDivider(),
                      ],
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).sendOnEnter,
                        setting: AppSettings.sendOnEnter,
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).swipeRightToLeftToReply,
                        setting: AppSettings.swipeRightToLeftToReply,
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).openAtFirstUnread,
                        subtitle: L10n.of(context).openAtFirstUnreadDescription,
                        setting: AppSettings.openAtFirstUnread,
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).sendAsGallery,
                        subtitle: L10n.of(context).sendAsGalleryDescription,
                        setting: AppSettings.useGalleries,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),
                Material(
                  clipBehavior: .hardEdge,
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: borderRadius,
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(
                          L10n.of(context).customEmojisAndStickers,
                          style: TextStyle(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      ListTile(
                        title: Text(L10n.of(context).customEmojisAndStickers),
                        subtitle: Text(
                          L10n.of(context).customEmojisAndStickersBody,
                        ),
                        onTap: () => context.go('/rooms/settings/chat/emotes'),
                        trailing: const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Icon(Icons.chevron_right_outlined),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Material(
                  clipBehavior: .hardEdge,
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: borderRadius,
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(
                          L10n.of(context).calls,
                          style: TextStyle(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).showCallButton,
                        subtitle: L10n.of(context).showCallButtonDescription,
                        setting: AppSettings.showCallButton,
                      ),
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).experimentalVideoCalls,
                        setting: AppSettings.experimentalVoip,
                        onChanged: (value) {
                          Matrix.of(context).createVoipPlugin();
                        },
                      ),
                      const ListDivider(),
                      if (PlatformInfos.isDesktop) ...[
                        SettingsSwitchListTile.adaptive(
                          title: L10n.of(context).pushToTalkHotkey,
                          subtitle: L10n.of(
                            context,
                          ).pushToTalkHotkeyDescription,
                          setting: AppSettings.pushToTalkHotkey,
                        ),
                        const ListDivider(),
                      ],
                      ListTile(
                        title: Text(L10n.of(context).ringtone),
                        subtitle: Text(L10n.of(context).ringtoneDescription),
                        trailing: const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Icon(Icons.chevron_right_outlined),
                        ),
                        onTap: () => context.push('/rooms/settings/ringtone'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
