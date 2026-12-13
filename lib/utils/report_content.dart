import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import 'package:Pulsly/widgets/matrix.dart';

/// Rapporteer een bericht of gebruiker aan de serverbeheerder.
///
/// De Matrix-spec kent alleen rapportage per gebeurtenis
/// (POST /rooms/{roomId}/report/{eventId}); voor een gebruiker gebruiken we
/// daarom diens lidmaatschapsgebeurtenis — dezelfde aanpak als FluffyChat.
Future<void> reportContent(
  Client client, {
  required String roomId,
  required String eventId,
  required int score,
  required String reason,
}) => client.request(
      RequestType.POST,
      '/client/v3/rooms/${Uri.encodeComponent(roomId)}'
      '/report/${Uri.encodeComponent(eventId)}',
      data: {'score': score, 'reason': reason},
    );

/// Meldflow: ernst kiezen, reden invullen, rapporteren en bevestigen.
Future<void> showReportFlow(
  BuildContext context, {
  required String roomId,
  required String eventId,
  String? title,
}) async {
  final l10n = L10n.of(context);
  final score = await showModalActionPopup<int>(
    context: context,
    title: title ?? l10n.reportMessage,
    cancelLabel: l10n.cancel,
    actions: [
      AdaptiveModalAction(value: -100, label: l10n.extremeOffensive),
      AdaptiveModalAction(value: -50, label: l10n.offensive),
      AdaptiveModalAction(value: 0, label: l10n.inoffensive),
    ],
  );
  if (score == null || !context.mounted) return;
  final reason = await showTextInputDialog(
    context: context,
    title: l10n.whyDoYouWantToReportThis,
    okLabel: l10n.ok,
    cancelLabel: l10n.cancel,
    hintText: l10n.reason,
  );
  if (reason == null || reason.isEmpty || !context.mounted) return;
  final client = Matrix.of(context).client;
  final result = await showFutureLoadingDialog(
    context: context,
    future: () => reportContent(
          client,
          roomId: roomId,
          eventId: eventId,
          score: score,
          reason: reason,
        ),
  );
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        result.error == null
            ? l10n.contentHasBeenReported
            : l10n.couldNotBeSent,
      ),
    ),
  );
}
