import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import '../../config/themes.dart';
import 'chat.dart';
import 'events/reply_content.dart';

class ReplyDisplay extends StatelessWidget {
  static const double height = 48.0;

  final ChatController controller;
  const ReplyDisplay(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final timeline = controller.timeline;
    final hasContent =
        controller.editEvent != null || controller.replyEvent != null;
    return AnimatedSize(
      duration: FluffyThemes.animationDuration,
      curve: FluffyThemes.animationCurve,
      alignment: Alignment.topCenter,
      child: !hasContent
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: height),
                child: Row(
                  children: <Widget>[
                    Padding(
                      padding: const .symmetric(horizontal: 8),
                      child: IconButton(
                        tooltip: L10n.of(context).close,
                        icon: const Icon(Icons.close),
                        onPressed: controller.cancelReplyEventAction,
                      ),
                    ),
                    Expanded(
                      child: controller.replyEvent != null && timeline != null
                          ? ReplyContent(
                              controller.replyEvent!,
                              timeline: timeline,
                            )
                          : _EditContent(
                              timeline != null
                                  ? controller.editEvent?.getDisplayEvent(
                                      timeline,
                                    )
                                  : controller.editEvent,
                            ),
                    ),
                    if (controller.replyEvent != null)
                      Padding(
                        padding: const .symmetric(horizontal: 8),
                        child: IconButton(
                          tooltip: L10n.of(context).mention,
                          icon: controller.replyMention
                              ? const Icon(Icons.notifications_active_outlined)
                              : const Icon(Icons.notifications_off_outlined),
                          onPressed: () {
                            controller.setReplyMention(!controller.replyMention);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _EditContent extends StatelessWidget {
  final Event? event;

  const _EditContent(this.event);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final event = this.event;
    if (event == null) {
      return const SizedBox.shrink();
    }
    return Row(
      children: <Widget>[
        Icon(Icons.edit, color: theme.colorScheme.primary),
        const SizedBox(width: 15.0),
        Expanded(
          child: Text(
            event
                .calcLocalizedBodyFallback(
                  MatrixLocals(L10n.of(context)),
                  withSenderNamePrefix: false,
                  hideReply: true,
                )
                .trim()
                .replaceAll('\n', ' '),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: TextStyle(color: theme.textTheme.bodyMedium!.color),
          ),
        ),
      ],
    );
  }
}
