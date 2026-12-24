import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat/recording_input_row.dart';
import 'package:Pulsly/pages/chat/recording_view_model.dart';
import 'package:Pulsly/shortcuts/chat/paste_shortcut.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/widgets/whats_app_ticks.dart';
import 'chat.dart';
import 'input_bar.dart';

class ChatInputRow extends StatelessWidget {
  final ChatController controller;

  static const double height = 56.0; // Touch target size

  const ChatInputRow(this.controller, {super.key});

  /// WhatsApp-stijl bijlagekiezer: een bottom sheet met een grid van iconen
  /// in plaats van een popup-menu.
  static void _showAttachmentGrid(BuildContext context, ChatController controller) {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outline.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 3,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 1.1,
                  children: [
                    _gridItem(sheetContext, theme, Icons.camera_alt_outlined, L10n.of(sheetContext).openCamera, 'camera', controller, const Color(0xFFD3396D)),
                    _gridItem(sheetContext, theme, Icons.photo_outlined, L10n.of(sheetContext).sendImage, 'image', controller, const Color(0xFFAC44CF)),
                    _gridItem(sheetContext, theme, Icons.video_library_outlined, L10n.of(sheetContext).sendVideo, 'video', controller, const Color(0xFFEF5350)),
                    _gridItem(sheetContext, theme, Icons.attachment_outlined, L10n.of(sheetContext).sendFile, 'file', controller, const Color(0xFF5E6AD2)),
                    _gridItem(sheetContext, theme, Icons.location_on_outlined, L10n.of(sheetContext).shareLocation, 'location', controller, const Color(0xFF1FA855)),
                    _gridItem(sheetContext, theme, Icons.person_outline, L10n.of(sheetContext).sendContact, 'contact', controller, const Color(0xFF009DE2)),
                    _gridItem(sheetContext, theme, Icons.poll_outlined, L10n.of(sheetContext).startPoll, 'poll', controller, const Color(0xFF00A884)),
                    _gridItem(sheetContext, theme, Icons.schedule_outlined, 'Inplannen', 'schedule', controller, const Color(0xFFE67E22)),
                    _gridItem(sheetContext, theme, Icons.history_outlined, 'Gepland', 'scheduled', controller, const Color(0xFF607D8B)),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _gridItem(
    BuildContext context,
    ThemeData theme,
    IconData icon,
    String label,
    String action,
    ChatController controller,
    Color circleColor,
  ) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        Navigator.pop(context);
        controller.onAddPopupMenuButtonSelected(action);
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: circleColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurface),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  /// Eén actie in de selectiebalk.
  static Widget _selectButton(
    BuildContext context,
    ThemeData theme, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool destructive = false,
  }) {
    return SizedBox(
      height: height,
      child: Semantics(
        label: label,
        button: true,
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: destructive
                ? theme.colorScheme.error
                : theme.colorScheme.onSurface,
          ),
          onPressed: onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 18),
              const SizedBox(width: 4),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return RecordingViewModel(
      builder: (context, recordingViewModel) {
        if (recordingViewModel.isRecording) {
          return RecordingInputRow(
            state: recordingViewModel,
            onSend: controller.onVoiceMessageSend,
            onVideoSend: controller.onVideoNoteSend,
          );
        }
        final showVoiceButton = AppSettings.showVoiceMessageButton.value;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: controller.selectMode
              ? <Widget>[
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          _selectButton(
                            context,
                            theme,
                            icon: Icons.copy_outlined,
                            label: L10n.of(context).copy,
                            onPressed: controller.copyEventsAction,
                          ),
                          _selectButton(
                            context,
                            theme,
                            icon: Icons.link,
                            label: L10n.of(context).copyLink,
                            onPressed: controller.copyLinkAction,
                          ),
                          _selectButton(
                            context,
                            theme,
                            icon: Icons.keyboard_arrow_left_outlined,
                            label: L10n.of(context).forward,
                            onPressed: controller.forwardEventsAction,
                          ),
                          if (controller.selectedEvents.length == 1 &&
                              controller.selectedEvents.first
                                  .getDisplayEvent(controller.timeline!)
                                  .status
                                  .isSent)
                            _selectButton(
                              context,
                              theme,
                              icon: Icons.keyboard_arrow_right,
                              label: L10n.of(context).reply,
                              onPressed: controller.replyAction,
                            ),
                          if (controller.selectedEvents.every(
                            (event) => event.status == EventStatus.error,
                          ))
                            _selectButton(
                              context,
                              theme,
                              icon: Icons.delete_forever_outlined,
                              label: L10n.of(context).delete,
                              destructive: true,
                              onPressed: controller.deleteErrorEventsAction,
                            )
                          else
                            _selectButton(
                              context,
                              theme,
                              icon: Icons.delete_outline,
                              label: L10n.of(context).delete,
                              destructive: true,
                              onPressed: controller.redactEventsAction,
                            ),
                        ],
                      ),
                    ),
                  ),
                ]
              : <Widget>[
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.0,
                        vertical: 8.0,
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: theme.inputBarColor,
                          borderRadius: BorderRadius.circular(24.0),
                          border: Border.all(
                            color: controller.sendController.text.isNotEmpty
                                ? theme.inputBarAccent.withValues(alpha: 0.4)
                                : theme.colorScheme.outline.withValues(alpha: 0.2),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: theme.colorScheme.shadow.withValues(alpha: 0.05),
                              blurRadius: 8.0,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                label: 'Paste image from clipboard',
                                button: true,
                                child: ChatPasteShortcut(
                                  onPaste: () {
                                    controller.sendImageFromClipBoard(null);
                                  },
                                  child: InputBar(
                                    room: controller.room,
                                    minLines: 1,
                                    // WhatsApp laat het invoerveld meegroeien tot
                                    // een flink aantal regels; daarna scrollt het.
                                    maxLines: 8,
                                    autofocus: !PlatformInfos.isMobile,
                                    keyboardType: TextInputType.multiline,
                                    textInputAction:
                                        AppSettings.sendOnEnter.value &&
                                            PlatformInfos.isMobile
                                        ? TextInputAction.send
                                        : null,
                                    onSubmitted: controller.onInputBarSubmitted,
                                    onSubmitImage: controller.sendImageFromClipBoard,
                                    focusNode: controller.inputFocus,
                                    controller: controller.sendController,
                                    decoration: InputDecoration(
                                      contentPadding: const EdgeInsets.only(
                                        left: 2.0,
                                        right: 2.0,
                                        bottom: 12.0,
                                        top: 12.0,
                                      ),
                                      counter: const SizedBox.shrink(),
                                      hintText: L10n.of(context).writeAMessage,
                                      hintStyle: TextStyle(
                                        fontSize: 15,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.5),
                                      ),
                                      hintMaxLines: 1,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      filled: false,
                                      prefixIconConstraints: const BoxConstraints(
                                        minWidth: 38,
                                        minHeight: 44,
                                      ),
                                      // WhatsApp-volgorde: emoji LINKS,
                                      // attachment (paperclip) RECHTS.
                                      prefixIcon: SizedBox(
                                        width: 40,
                                        height: 44,
                                        child: IconButton(
                                          tooltip: L10n.of(context).emojis,
                                          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                          iconSize: 22,
                                          padding: EdgeInsets.zero,
                                          icon: Icon(
                                            controller.showEmojiPicker
                                                ? Icons.emoji_emotions
                                                : Icons.emoji_emotions_outlined,
                                          ),
                                          onPressed: controller.emojiPickerAction,
                                        ),
                                      ),
                                      suffixIcon: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: L10n.of(context).sendFile,
                                            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                            iconSize: 22,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints.tightFor(
                                              width: 36,
                                              height: 44,
                                            ),
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(Icons.attach_file),
                                            onPressed: () => _showAttachmentGrid(context, controller),
                                          ),
                                          // Net als WhatsApp: terwijl je typt
                                          // verdwijnt de camera-knop zodat de
                                          // tekst meer breedte krijgt; is het
                                          // veld leeg, dan staat hij er weer.
                                          if (controller.sendController.text.isEmpty)
                                            IconButton(
                                              tooltip: L10n.of(context).openCamera,
                                              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                              iconSize: 22,
                                              padding: EdgeInsets.zero,
                                              constraints: const BoxConstraints.tightFor(
                                                width: 36,
                                                height: 44,
                                              ),
                                              visualDensity: VisualDensity.compact,
                                              icon: const Icon(Icons.camera_alt_outlined),
                                              onPressed: () => controller
                                                  .onAddPopupMenuButtonSelected('camera'),
                                            ),
                                        ],
                                      ),
                                    ),
                                    onChanged: controller.onInputBarChanged,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (showVoiceButton ||
                      controller.sendController.text.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: SizedBox(
                        height: 48,
                        width: 48,
                        child: Material(
                          color: theme.sendButtonColor,
                          shape: const CircleBorder(),
                          elevation:
                              controller.sendController.text.isNotEmpty ? 2 : 0,
                          shadowColor: theme.sendButtonColor.withValues(
                            alpha: 0.3,
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap:
                                showVoiceButton &&
                                    PlatformInfos.platformCanRecord &&
                                    controller.sendController.text.isEmpty
                                ? () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        margin: const EdgeInsets.only(
                                          bottom: height + 20,
                                          left: 16,
                                          right: 16,
                                          top: 16,
                                        ),
                                        showCloseIcon: true,
                                        content: Text(
                                          L10n.of(
                                            context,
                                          ).longPressToRecordVoiceMessage,
                                        ),
                                      ),
                                    );
                                  }
                                : controller.sendController.text.isNotEmpty
                                ? () {
                                    HapticFeedback.lightImpact();
                                    controller.send();
                                  }
                                : null,
                            onLongPress:
                                showVoiceButton &&
                                    PlatformInfos.platformCanRecord &&
                                    controller.sendController.text.isEmpty
                                ? () => recordingViewModel.startRecording(
                                    controller.room,
                                  )
                                : null,
                            child: AnimatedSwitcher(
                              duration: MediaQuery.of(context).disableAnimations
                                  ? Duration.zero
                                  : const Duration(milliseconds: 200),
                              child: controller.sendController.text.isNotEmpty
                                  ? WhatsAppSendIcon(
                                      key: const ValueKey('send'),
                                      color: theme.sendButtonIconColor,
                                      size: 22,
                                    )
                                  : Icon(
                                      recordingViewModel.recordingMode ==
                                              RecordingMode.video
                                          ? Icons.videocam_outlined
                                          : Icons.mic_none_outlined,
                                      key: const ValueKey('mic'),
                                      color: theme.sendButtonIconColor,
                                      size: 22,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
        );
      },
    );
  }
}
