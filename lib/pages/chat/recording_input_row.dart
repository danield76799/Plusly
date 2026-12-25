import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat/chat_input_row.dart';
import 'package:Pulsly/pages/chat/recording_view_model.dart';
import 'package:Pulsly/widgets/whats_app_ticks.dart';

class RecordingInputRow extends StatelessWidget {
  final RecordingViewModelState state;
  final Future<void> Function(String, int, List<int>, String) onSend;
  final Future<void> Function(String, int, String)? onVideoSend;
  const RecordingInputRow({
    required this.state,
    required this.onSend,
    this.onVideoSend,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    // Video recording is now handled by VideoNoteRecordingDialog,
    // so this widget only handles audio recording.
    return _AudioRecordingInputRow(state: state, onSend: onSend);
  }
}

class _AudioRecordingInputRow extends StatelessWidget {
  final RecordingViewModelState state;
  final Future<void> Function(String, int, List<int>, String) onSend;

  const _AudioRecordingInputRow({required this.state, required this.onSend});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const maxDecibalWidth = 36.0;
    final time =
        '${state.duration.inMinutes.toString().padLeft(2, '0')}:${(state.duration.inSeconds % 60).toString().padLeft(2, '0')}';
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -250) {
          HapticFeedback.mediumImpact();
          state.cancel();
        }
      },
      child: SizedBox(
        height: ChatInputRow.height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SizedBox(width: 4),
            Container(
              alignment: Alignment.center,
              width: 44,
              child: IconButton(
                tooltip: L10n.of(context).cancel,
                icon: const Icon(Icons.delete_outlined),
                color: theme.colorScheme.error,
                onPressed: state.cancel,
              ),
            ),
            if (state.isPaused)
              Container(
                alignment: Alignment.center,
                width: 44,
                child: IconButton(
                  tooltip: L10n.of(context).resume,
                  icon: const Icon(Icons.play_circle_outline_outlined),
                  onPressed: state.resume,
                ),
              )
            else
              Container(
                alignment: Alignment.center,
                width: 44,
                child: IconButton(
                  tooltip: L10n.of(context).pause,
                  icon: const Icon(Icons.pause_circle_outline_outlined),
                  onPressed: state.pause,
                ),
              ),
            Icon(
              Icons.fiber_manual_record,
              size: 10,
              color: state.isPaused ? theme.colorScheme.outline : Colors.red,
            ),
            const SizedBox(width: 6),
            Text(
              time,
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const width = 4;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: state.amplitudeTimeline.reversed
                        .take((constraints.maxWidth / (width + 2)).floor())
                        .toList()
                        .reversed
                        .map(
                          (amplitude) => Container(
                            margin: const EdgeInsets.only(left: 2),
                            width: width.toDouble(),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                            height: maxDecibalWidth * (amplitude / 100),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              style: IconButton.styleFrom(
                disabledBackgroundColor: theme.sendButtonColor.withAlpha(128),
                backgroundColor: theme.sendButtonColor,
                foregroundColor: theme.sendButtonIconColor,
              ),
              tooltip: L10n.of(context).sendAudio,
              icon: state.isSending
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator.adaptive(
                        valueColor: AlwaysStoppedAnimation<Color>(
                          theme.sendButtonIconColor,
                        ),
                      ),
                    )
                  : WhatsAppSendIcon(
                      color: theme.sendButtonIconColor,
                      size: 20,
                    ),
              onPressed: state.isSending
                  ? null
                  : () => state.stopAndSend(onSend),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
