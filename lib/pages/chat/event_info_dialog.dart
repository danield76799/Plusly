import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/adaptive_bottom_sheet.dart';
import 'package:Pulsly/utils/date_time_extension.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:Pulsly/utils/room_status_extension.dart';
import 'package:Pulsly/widgets/avatar.dart';
import 'package:Pulsly/widgets/list_divider.dart';
import 'package:Pulsly/widgets/whats_app_ticks.dart';

extension EventInfoDialogExtension on Event {
  void showInfoDialog(BuildContext context, {Timeline? timeline}) =>
      showAdaptiveBottomSheet(
        context: context,
        builder: (context) => EventInfoDialog(
          l10n: L10n.of(context),
          event: this,
          timeline: timeline,
        ),
      );
}

/// WhatsApp-stijl "Berichtinfo": bovenaan een voorbeeld van het bericht met
/// de statusregels (Gelezen / Bezorgd), daaronder wie het wel en niet gelezen
/// heeft — met tijdstippen. De ruwe event-JSON zit onderaan achter een
/// uitklapbare sectie voor debug-doeleinden.
class EventInfoDialog extends StatelessWidget {
  final Event event;
  final L10n l10n;
  final Timeline? timeline;

  const EventInfoDialog({
    required this.event,
    required this.l10n,
    this.timeline,
    super.key,
  });

  String prettyJson(MatrixEvent event) {
    const decoder = JsonDecoder();
    const encoder = JsonEncoder.withIndent('    ');
    final object = decoder.convert(jsonEncode(event.toJson()));
    return encoder.convert(object);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final room = event.room;
    final client = room.client;
    final ownMessage = event.senderId == client.userID;
    final sender = event.senderFromMemoryOrFallback;

    // Wie heeft dit bericht (tot en met) gelezen? De timeline-versie kijkt
    // naar leesbevestigingen t/m dit bericht; zonder timeline valt terug op
    // de receipts die precies op dit event wijzen.
    final allReceipts = timeline != null
        ? room.getReceipts(timeline!, eventId: event.eventId)
        : event.receipts;

    // De afzender heeft zijn eigen bericht altijd 'gelezen' en telt niet mee.
    final readReceipts =
        allReceipts.where((r) => r.user.id != event.senderId).toList()
          ..sort((a, b) => b.time.compareTo(a.time));
    final readUserIds = readReceipts.map((r) => r.user.id).toSet();

    final notReadYet =
        room
            .getParticipants([Membership.join])
            .where(
              (u) => u.id != event.senderId && !readUserIds.contains(u.id),
            )
            .toList()
          ..sort(
            (a, b) => a
                .calcDisplayname()
                .toLowerCase()
                .compareTo(b.calcDisplayname().toLowerCase()),
          );

    final everyoneRead = notReadYet.isEmpty;
    final latestRead = readReceipts.isEmpty ? null : readReceipts.first.time;

    // Voorbeeld van het bericht in de eigen bubbelkleuren.
    final useWhatsAppGreen = ownMessage && AppSettings.whatsAppGreenOwnBubble.value;
    final bubbleColor = !ownMessage
        ? theme.incomingBubbleColor
        : useWhatsAppGreen
        ? theme.whatsAppBubbleColor
        : theme.bubbleColor;
    final onBubbleColor = !ownMessage
        ? theme.colorScheme.onSurface
        : useWhatsAppGreen
        ? theme.whatsAppOnBubbleColor
        : theme.onBubbleColor;

    final body =
        (timeline != null ? event.getDisplayEvent(timeline!) : event)
            .calcLocalizedBodyFallback(MatrixLocals(l10n));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.messageInfo),
        leading: CloseButton(
          onPressed: Navigator.of(context, rootNavigator: false).pop,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          // —— Bericht + statusregels ——
          Material(
            clipBehavior: Clip.hardEdge,
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppConfig.borderRadius),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Avatar(
                        mxContent: sender.avatarUrl,
                        name: sender.calcDisplayname(),
                        size: 24,
                        client: client,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sender.calcDisplayname(),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: ownMessage
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.8,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: bubbleColor,
                        borderRadius: BorderRadius.circular(
                          AppConfig.borderRadius,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            body,
                            style: TextStyle(color: onBubbleColor),
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                event.originServerTs.localizedMessageTime(
                                  context,
                                ),
                                style: TextStyle(
                                  color: onBubbleColor.withValues(alpha: 0.85),
                                  fontSize: 11,
                                ),
                              ),
                              if (ownMessage) ...[
                                const SizedBox(width: 4),
                                WhatsAppTicks(
                                  doubleTick: latestRead != null,
                                  height: 11,
                                  color: latestRead != null
                                      ? theme.readReceiptBlue
                                      : Colors.grey,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // —— WhatsApp-stijl statusregels voor eigen berichten ——
          if (ownMessage) ...[
            const SizedBox(height: 8),
            Material(
              clipBehavior: Clip.hardEdge,
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              child: Column(
                children: [
                  _StatusRow(
                    icon: WhatsAppTicks(
                      doubleTick: true,
                      height: 15,
                      color: latestRead != null
                          ? theme.readReceiptBlue
                          : Colors.grey,
                    ),
                    label: l10n.messageInfoRead,
                    trailing: latestRead?.localizedTime(context) ?? '—',
                  ),
                  const ListDivider(),
                  _StatusRow(
                    icon: WhatsAppTicks(
                      doubleTick: false,
                      height: 15,
                      color: Colors.grey,
                    ),
                    label: l10n.messageInfoDelivered,
                    trailing: event.originServerTs.localizedTime(context),
                  ),
                ],
              ),
            ),
          ],

          // —— Wie heeft het gelezen ——
          if (readReceipts.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionHeader(
              text: everyoneRead
                  ? l10n.messageInfoReadByEveryone
                  : l10n.messageInfoRead,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 4),
            Material(
              clipBehavior: Clip.hardEdge,
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              child: Column(
                children: [
                  for (var i = 0; i < readReceipts.length; i++) ...[
                    if (i > 0) const ListDivider(),
                    _UserRow(
                      user: readReceipts[i].user,
                      client: client,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          WhatsAppTicks(
                            doubleTick: true,
                            height: 12,
                            color: theme.readReceiptBlue,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            readReceipts[i].time.localizedTime(context),
                            style: TextStyle(
                              fontSize: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // —— Wie nog niet ——
          if (notReadYet.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionHeader(
              text: l10n.messageInfoNotReadYet,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 4),
            Material(
              clipBehavior: Clip.hardEdge,
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              child: Column(
                children: [
                  for (var i = 0; i < notReadYet.length; i++) ...[
                    if (i > 0) const ListDivider(),
                    _UserRow(
                      user: notReadYet[i],
                      client: client,
                      trailing: WhatsAppTicks(
                        doubleTick: false,
                        height: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // —— Technische details (debug) ——
          const SizedBox(height: 16),
          Material(
            clipBehavior: Clip.hardEdge,
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppConfig.borderRadius),
            child: Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                shape: const Border(),
                title: Text(l10n.messageInfoTechnicalDetails),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Material(
                      borderRadius: BorderRadius.circular(AppConfig.borderRadius),
                      color: theme.colorScheme.surfaceContainer,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        scrollDirection: Axis.horizontal,
                        child: SelectableText(
                          prettyJson(MatrixEvent.fromJson(event.toJson())),
                          style: TextStyle(color: theme.colorScheme.onSurface),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  final Color color;

  const _SectionHeader({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final Widget icon;
  final String label;
  final String trailing;

  const _StatusRow({
    required this.icon,
    required this.label,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          SizedBox(width: 20, height: 20, child: Center(child: icon)),
          const SizedBox(width: 16),
          Expanded(child: Text(label)),
          Text(
            trailing,
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  final User user;
  final Client client;
  final Widget trailing;

  const _UserRow({
    required this.user,
    required this.client,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Avatar(
            mxContent: user.avatarUrl,
            name: user.calcDisplayname(),
            size: 36,
            client: client,
            presenceUserId: user.stateKey,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              user.calcDisplayname(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          DefaultTextStyle(
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            child: trailing,
          ),
        ],
      ),
    );
  }
}
