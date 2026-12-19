import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/app_emojis.dart';
import 'package:Pulsly/pages/chat/chat.dart';
import 'package:Pulsly/utils/app_logger.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import '../../config/themes.dart';

class ReactionsPicker extends StatelessWidget {
  final ChatController controller;

  const ReactionsPicker(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (controller.showEmojiPicker) return const SizedBox.shrink();
    final display =
        controller.editEvent == null &&
        controller.replyEvent == null &&
        controller.room.canSendDefaultMessages &&
        controller.selectedEvents.isNotEmpty;
    return AnimatedContainer(
      duration: FluffyThemes.animationDuration,
      curve: FluffyThemes.animationCurve,
      height: (display) ? 56 : 0,
      child: Material(
        color: Colors.transparent,
        child: Builder(
          builder: (context) {
            if (!display) {
              return const SizedBox.shrink();
            }
            final emojis = List<String>.from(AppEmojis.emojis);
            final allReactionEvents = controller.selectedEvents.first
                .aggregatedEvents(
                  controller.timeline!,
                  RelationshipTypes.reaction,
                )
                .where(
                  (event) =>
                      event.senderId == event.room.client.userID &&
                      event.type == 'm.reaction',
                );

            for (final event in allReactionEvents) {
              try {
                emojis.remove(event.content.tryGetMap('m.relates_to')!['key']);
              } catch (e, s) {
                AppLogger.debug(
                  'Reactie-sleutel kon niet worden gelezen',
                  e,
                  s,
                );
              }
            }
            return Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onInverseSurface,
                      borderRadius: const BorderRadius.only(
                        bottomRight: Radius.circular(AppConfig.borderRadius),
                      ),
                    ),
                    padding: const EdgeInsets.only(right: 1),
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: emojis.length,
                      itemBuilder: (c, i) => InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => controller.sendEmojiAction(emojis[i]),
                        child: Container(
                          width: 56,
                          height: 56,
                          alignment: Alignment.center,
                          child: Text(
                            emojis[i],
                            style: const TextStyle(fontSize: 30),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 36,
                    height: 56,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onInverseSurface,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add_outlined),
                  ),
                  onTap: () =>
                      controller.pickEmojiReactionAction(allReactionEvents),
                  onLongPress: () async {
                    // Vrije tekst-reactie (WhatsApp-stijl): de gebruiker typt
                    // een woord of korte zin als reactietoets.
                    final tekst = await showTextInputDialog(
                      context: context,
                      title: 'Vrije reactie',
                      hintText: 'Bijv. oké, grappig, bel me…',
                      okLabel: 'Reageer',
                      cancelLabel: 'Annuleer',
                    );
                    if (tekst != null && tekst.trim().isNotEmpty) {
                      controller.sendEmojiAction(tekst.trim());
                    }
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
