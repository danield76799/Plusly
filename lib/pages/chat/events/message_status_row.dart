import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/utils/date_time_extension.dart';
import 'package:Pulsly/widgets/whats_app_ticks.dart';

/// Voettekst van een bericht: de tijd, optioneel een bewerkingsicoon en de
/// afleverstatus (vinkjes).
///
/// Let op: hier géén `spacing` op de [Wrap] gebruiken. RenderWrap rekent die
/// niet mee in zijn intrinsic width, waardoor de bubbel te smal wordt en de
/// tijd links uit de bubbel loopt (afgekapte "14:00"). De ruimte tussen de
/// onderdelen zit daarom als echte [SizedBox] erin.
class MessageStatusRow extends StatelessWidget {
  final DateTime timestamp;
  final bool edited;
  final bool ownMessage;
  final bool hasBeenRead;
  final EventStatus status;
  final Color color;

  const MessageStatusRow({
    required this.timestamp,
    required this.ownMessage,
    required this.hasBeenRead,
    required this.status,
    required this.color,
    this.edited = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 2,
      children: [
        Text(
          timestamp.localizedMessageTime(context),
          style: TextStyle(color: color, fontSize: 11),
        ),
        if (edited) ...[
          const SizedBox(width: 4),
          Icon(Icons.edit_outlined, color: color, size: 13),
        ],
        if (ownMessage) ...[
          const SizedBox(width: 4),
          if (status == EventStatus.sending)
            Icon(Icons.watch_later_outlined, color: color, size: 12)
          else if (status == EventStatus.error)
            Icon(Icons.error_outline, color: color, size: 12)
          else
            // WhatsApp-vinkjes: enkel grijs = verzonden, dubbel blauw =
            // gelezen. De kleurovergang wordt zacht geanimeerd.
            TweenAnimationBuilder<Color?>(
              tween: ColorTween(
                end: hasBeenRead
                    ? Theme.of(context).readReceiptBlue
                    : Colors.grey,
              ),
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              builder: (context, color, _) => WhatsAppTicks(
                doubleTick: hasBeenRead,
                color: color ?? Colors.grey,
                height: 11,
              ),
            ),
        ],
      ],
    );
  }
}
