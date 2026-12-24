import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:Pulsly/utils/string_color.dart';
import 'package:Pulsly/widgets/mxc_image.dart';

class ReplyContent extends StatelessWidget {
  final Event replyEvent;
  final bool ownMessage;
  final Timeline? timeline;
  final Color? textColor;
  final bool noBubble;

  const ReplyContent(
    this.replyEvent, {
    this.textColor,
    this.noBubble = false,
    this.ownMessage = false,
    super.key,
    this.timeline,
  });

  static const BorderRadius borderRadius = BorderRadius.only(
    topLeft: Radius.circular(6),
    bottomLeft: Radius.circular(6),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final timeline = this.timeline;
    final displayEvent = timeline != null
        ? replyEvent.getDisplayEvent(timeline)
        : replyEvent;
    // Zelfde regel als message_content: de schaal komt van de MediaQuery, niet
    // van een tweede vermenigvuldiging hier.
    final fontSize = AppSettings.messageFontSize.value;

    final isReplyToSelf =
        displayEvent.senderId == displayEvent.room.client.userID;
    final hasMediaThumbnail =
        !displayEvent.redacted &&
        {
          MessageTypes.Image,
          MessageTypes.Video,
          MessageTypes.Sticker,
        }.contains(displayEvent.messageType);

    // Subtiele donkere/lichte achtergrondtint zoals WhatsApp.
    final bgColor = (textColor ?? theme.colorScheme.onSurface)
        .withValues(alpha: theme.brightness == Brightness.dark ? 0.10 : 0.06);

    return FutureBuilder<User?>(
      initialData: displayEvent.senderFromMemoryOrFallback,
      future: displayEvent.fetchSenderUser(),
      builder: (context, snapshot) {
        final senderName =
            snapshot.data?.calcDisplayname() ??
            displayEvent.senderFromMemoryOrFallback.calcDisplayname();
        final accentColor = isReplyToSelf
            ? const Color(0xFF00A884)
            : (theme.brightness == Brightness.light
                ? senderName.color
                : senderName.lightColorText);

        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(6),
          ),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // WhatsApp-stijl 4px gekleurde accentbalk links.
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(6),
                      bottomLeft: Radius.circular(6),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          senderName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: fontSize - 1,
                            color: accentColor,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          displayEvent
                              .calcLocalizedBodyFallback(
                                MatrixLocals(L10n.of(context)),
                                withSenderNamePrefix: false,
                                hideReply: true,
                                plaintextBody: true,
                              )
                              .split('\n')
                              .first,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: fontSize - 1.5,
                            color: (textColor ?? theme.colorScheme.onSurface)
                                .withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (hasMediaThumbnail) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: MxcImage(
                      event: displayEvent,
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      isThumbnail: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
