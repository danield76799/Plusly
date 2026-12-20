part of 'chat.dart';

extension ChatMessageActions on ChatController {

  String _getSelectedEventString() {
    var copyString = '';
    if (selectedEvents.length == 1) {
      return selectedEvents.first
          .getDisplayEvent(timeline!)
          .calcLocalizedBodyFallback(MatrixLocals(L10n.of(context)));
    }
    final myUserIds = Matrix.of(context)
        .currentBundle
        ?.map((client) => client!.userID)
        .whereType<String>()
        .toSet() ??
        <String>{};
    for (final event in selectedEvents) {
      if (copyString.isNotEmpty) copyString += '\n\n';
      final displayEvent = event.getDisplayEvent(timeline!);
      // Eigen berichten zonder "Jij: " — daar is de afzendernaam toch al
      // duidelijk. Berichten van anderen houden hun naam, zodat de
      // gekopieerde tekst leesbaar blijft wie wat zei.
      copyString += displayEvent.calcLocalizedBodyFallback(
        MatrixLocals(L10n.of(context)),
        withSenderNamePrefix: !myUserIds.contains(event.senderId),
      );
    }
    return copyString;
  }

  void copyEventsAction() {
    Clipboard.setData(ClipboardData(text: _getSelectedEventString()));
    _extensionSetState(() {
      showEmojiPicker = false;
      _selection.clear();
    });
    // Bevestiging: zonder snackbar weet je niet of het kopiëren lukte.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(L10n.of(context).copiedToClipboard)),
    );
  }

  void copyLinkAction({Event? event}) {
    Clipboard.setData(
      ClipboardData(
        text: event != null
            ? event.getLink()
            : selectedEvents.map((event) => event.getLink()).join('\n'),
      ),
    );
    _extensionSetState(() {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context).copiedToClipboard)),
      );
      showEmojiPicker = false;
      _selection.clear();
    });
  }

  void recoverEventAction({Event? event}) async {
    final mx = Matrix.of(context);
    if (!await mx.client.isSynapseAdministrator()) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context).errorRecoveringMessageNoAdmin)),
      );
      return;
    }
    event ??= selectedEvents.single;
    await mx.client.reportEvent(
      roomId,
      event.eventId,
      reason: "Plusly Redacted Event Recover",
    );

    final reports = await mx.client.getEventReports();
    final report = reports.firstWhere(
      (rep) => rep['room_id'] == roomId && rep['event_id'] == event!.eventId,
    );
    final recoveredEvent = await mx.client.getReportedEvent(report['id']);
    if (!context.mounted) return;

    if (recoveredEvent == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context).errorRecoveringMessage)),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (BuildContext ctx) {
          return RecoveredEventDialog(
            event: recoveredEvent,
            timeline: timeline!,
          );
        },
        fullscreenDialog: true,
      ),
    );
  }

  void translateEventAction({Event? event}) async {
    if (!AppSettings.messageTranslation.value) {
      return;
    }
    event ??= selectedEvents.single;

    ScaffoldMessenger.of(
      context,
    ).showLoadingSnackBar(L10n.of(context).translating);
    var text = event.isRichMessage ? event.formattedText : event.text;
    final content = {...event.content};
    try {
      text = await Translator.translate(
        text,
        AppSettings.translationTargetLanguage.value.isEmpty
            ? PlatformDispatcher.instance.locale.languageCode
            : AppSettings.translationTargetLanguage.value,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context).errorTranslatingMessage)),
      );
      return;
    }
    if (!context.mounted) return;
    if (event.isRichMessage) {
      content['formatted_body'] = text;
    } else {
      content['body'] = text;
    }
    content['xyz.extera.translated'] = true;
    ScaffoldMessenger.of(context).clearSnackBars();
    await showAdaptiveBottomSheet(
      context: context,
      builder: (BuildContext ctx) {
        return TranslatedEventDialog(
          event: Event(
            content: content,
            type: 'm.room.message',
            eventId: event!.eventId,
            senderId: event.senderId,
            originServerTs: event.originServerTs,
            room: room,
          ),
          timeline: timeline!,
        );
      },
    );
  }

  void reportEventAction({Event? event}) async {
    event ??= selectedEvents.single;
    final reason = await showTextInputDialog(
      context: context,
      title: L10n.of(context).whyDoYouWantToReportThis,
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
      hintText: L10n.of(context).reason,
    );
    if (!context.mounted) return;
    if (reason == null || reason.isEmpty) return;
    final result = await showFutureLoadingDialog(
      context: context,
      future: () => Matrix.of(context).client.reportEvent(
        event!.roomId!,
        event.eventId,
        reason: reason,
      ),
    );
    if (result.error != null) return;
    _extensionSetState(() {
      showEmojiPicker = false;
      _selection.clear();
    });
  }

  void deleteErrorEventsAction() async {
    try {
      if (selectedEvents.any((event) => event.status != EventStatus.error)) {
        throw Exception(
          'Tried to delete failed to send events but one event is not failed to sent',
        );
      }
      for (final event in selectedEvents) {
        await event.cancelSend();
      }
      _extensionSetState(_selection.clear);
    } catch (e, s) {
      if (!context.mounted) return;
      ErrorReporter(
        context,
        'Error while delete error events action',
      ).onErrorCallback(e, s);
    }
  }

  void discussAction({Event? threadRootEvent}) async {
    final event = threadRootEvent ?? selectedEvents.first;
    if (!room.threads.containsKey(event.eventId)) {
      room.threads[event.eventId] = Thread(
        room: room,
        rootEvent: event,
        client: room.client,
        currentUserParticipated: false,
        count: 0,
        highlightCount: 0,
        notificationCount: 0,
      );
    }

    context.go('/rooms/$roomId/threads/${event.eventId}');
    _selection.clear();
  }

  void endPollAction({Event? event}) async {
    event ??= selectedEvents.first;
    final client = currentRoomBundle.firstWhere(
      (cl) => event!.senderId == cl!.userID,
      orElse: () => null,
    );
    if (client == null) return;
    if (event.senderId != client.userID) return;
    await room.sendEvent({
      'org.matrix.msc1767.text': 'Ended poll',
      'm.relates_to': {'rel_type': 'm.reference', 'event_id': event.eventId},
      'body': 'Ended poll',
    }, type: 'org.matrix.msc3381.poll.end');
  }

  void redactEventsAction({Event? event}) async {
    final events = event != null ? [event] : selectedEvents;
    final reasonInput = events.any((event) => event.status.isSent)
        ? await showTextInputDialog(
            context: context,
            title: L10n.of(context).redactMessage,
            message: L10n.of(context).redactMessageDescription,
            isDestructive: true,
            hintText: L10n.of(context).optionalRedactReason,
            okLabel: L10n.of(context).remove,
            cancelLabel: L10n.of(context).cancel,
          )
        : null;
    if (reasonInput == null) return;
    if (!context.mounted) return;
    final reason = reasonInput.isEmpty ? null : reasonInput;
    for (final event in events) {
      await showFutureLoadingDialog(
        context: context,
        future: () async {
          if (event.status.isSent) {
            if (event.canRedact) {
              await event.redactEvent(reason: reason);
            } else {
              final client = currentRoomBundle.firstWhere(
                (cl) => events.first.senderId == cl!.userID,
                orElse: () => null,
              );
              if (client == null) {
                return;
              }
              final room = client.getRoomById(roomId)!;
              await Event.fromJson(
                event.toJson(),
                room,
              ).redactEvent(reason: reason);
            }
          } else {
            await event.cancelSend();
          }
        },
      );
      if (!context.mounted) return;
    }
    _extensionSetState(() {
      showEmojiPicker = false;
      _selection.clear();
    });
  }

  List<Client?> get currentRoomBundle {
    final clients = Matrix.of(context).currentBundle;
    if (clients == null) {
      Logs().w('currentBundle is null, returning empty list');
      return [];
    }
    clients.removeWhere((c) => c!.getRoomById(roomId) == null);
    return clients;
  }

  bool get canRedactSelectedEvents {
    if (isArchived) return false;
    final clients = Matrix.of(context).currentBundle;
    for (final event in selectedEvents) {
      if (!event.status.isSent) return false;
      if (event.canRedact == false &&
          !(clients!.any((cl) => event.senderId == cl!.userID))) {
        return false;
      }
    }
    return true;
  }

  bool get canPinSelectedEvents {
    if (isArchived ||
        !room.canChangeStateEvent(EventTypes.RoomPinnedEvents) ||
        selectedEvents.length != 1 ||
        !selectedEvents.single.status.isSent) {
      return false;
    }
    return true;
  }

  bool get canEditSelectedEvents {
    if (isArchived ||
        selectedEvents.length != 1 ||
        !selectedEvents.first.status.isSent) {
      return false;
    }
    return currentRoomBundle.any(
      (cl) => selectedEvents.first.senderId == cl!.userID,
    );
  }

  void forwardEventsAction({Event? event}) async {
    final timeline = this.timeline;
    final forwardEvents = selectedEvents.isEmpty
        ? [event!]
        : selectedEvents.map((e) => e.getDisplayEvent(timeline!)).toList();

    await showScaffoldDialog(
      context: context,
      builder: (context) => ShareScaffoldDialog(
        items: forwardEvents
            .map((e) => ContentShareItem(e.content.copy()))
            .toList(),
      ),
    );
    if (!context.mounted) return;
    _extensionSetState(() => _selection.clear());
  }

  void sendAgainAction({Event? event}) {
    event ??= selectedEvents.first;
    if (event.status.isError) {
      event.sendAgain();
    }
    final allEditEvents = event
        .aggregatedEvents(timeline!, RelationshipTypes.edit)
        .firstWhereOrNull(
      (e) => e.status.isError);
    if (allEditEvents != null) {
      allEditEvents.sendAgain();
    }
    _extensionSetState(() => _selection.clear());
  }

  void replyAction({Event? replyTo}) {
    _extensionSetState(() {
      replyEvent = replyTo ?? selectedEvents.first;
      _selection.clear();
    });
    inputFocus.requestFocus();
  }

  void setReplyMention(bool b) {
    _extensionSetState(() {
      replyMention = b;
    });
  }

  Future<void> openScheduledMessages() async {
    final messages = (await ScheduledMessageManager.loadAll())
        .where((m) => m.roomId == room.id && !m.sent)
        .toList();
    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Geplande berichten (${messages.length})',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            if (messages.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Geen geplande berichten voor deze chat.',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: messages.length,
                  itemBuilder: (ctx, i) {
                    final m = messages[i];
                    return ListTile(
                      leading: const Icon(Icons.schedule_outlined),
                      title: Text(m.content, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(m.scheduledAt.toLocal().toString().substring(0, 16)),
                      trailing: IconButton(
                        tooltip: 'Annuleren',
                        icon: const Icon(Icons.cancel_outlined),
                        onPressed: () async {
                          await ScheduledMessageManager.cancel(m.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) _extensionSetState(() {});
                        },
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> scheduleMessageAction() async {
    final text = sendController.text;
    if (text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Typ eerst een bericht in de composer.')),
      );
      return;
    }
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 5))),
    );
    if (time == null || !context.mounted) return;
    final when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (when.isBefore(DateTime.now())) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kies een toekomstig tijdstip.')),
        );
      }
      return;
    }
    try {
      await ScheduledMessageManager.schedule(
        roomId: room.id,
        clientName: Matrix.of(context).client.clientName,
        content: text.trim(),
        when: when,
      );
      sendController.clear();
      _clearComposer();
      await AppSettings.store.remove('draft_$roomId');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gepland voor ${when.day}-${when.month} ${when.hour}:${when.minute.toString().padLeft(2, '0')}')),
        );
        if (context.mounted) _extensionSetState(() {});
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Inplannen mislukt: $e')),
        );
      }
    }
  }

  void sendPollAction() async {
    await showAdaptiveDialog(
      context: context,
      useRootNavigator: false,
      builder: (c) =>
          SendPollDialog(room: room, thread: thread, outerContext: context),
    );
    replyEvent = null;
  }

  void sendFileAction({FileType type = .any}) async {
    final files = await selectFiles(context, allowMultiple: true, type: type);
    if (!context.mounted) return;
    if (files.isEmpty) {
      Logs().v("Returning in sendFileAction, bc files.isEmpty==true");
      return;
    }
    await showAdaptiveDialog(
      context: context,
      useRootNavigator: false,
      builder: (c) => SendFileDialog(
        files: files,
        room: room,
        thread: thread,
        outerContext: context,
        replyEvent: replyEvent,
        onClearReply: () {
          replyEvent = null;
        },
      ),
    );
    // replyEvent = null;
  }

  // Scrolls to the bottom after a media file has been sent, mirroring the
  // behaviour of send() for text. Media uploads resolve after the dialog
  // closes, so the conversation would otherwise stay where it was.
  void scrollDownAfterSend() {
    updateView();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final sc = scrollController;
      if (!sc.hasClients) return;
      // Only auto-scroll if the user is already near the bottom.
      if (sc.position.pixels <= 80) sc.jumpTo(0);
    });
  }

  void sendImageFromClipBoard(Uint8List? image) async {
    if (PlatformInfos.isLinux) {
      final pastedImage = await getImageFromClipboardLinux();
      if (!context.mounted) return;
      if (pastedImage == null) return;
      await showAdaptiveDialog(
        context: context,
        builder: (c) => SendFileDialog(
          files: [
            XFile.fromData(
              pastedImage,
              mimeType: 'image/png',
              // name: 'clipboard_image.png',
            ),
          ],
          room: room,
          thread: thread,
          outerContext: context,
          replyEvent: replyEvent,
          onClearReply: () {
            replyEvent = null;
          },
          onSent: scrollDownAfterSend,
        ),
      );
      return;
    }
    if (image == null) return;
    await showAdaptiveDialog(
      context: context,
      useRootNavigator: false,
      builder: (c) => SendFileDialog(
        files: [XFile.fromData(image)],
        room: room,
        thread: thread,
        outerContext: context,
        replyEvent: replyEvent,
        onClearReply: () {
          replyEvent = null;
        },
        onSent: scrollDownAfterSend,
      ),
    );
  }

  void openCameraAction() async {
    // Make sure the textfield is unfocused before opening the camera
    FocusScope.of(context).requestFocus(FocusNode());
    final file = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 70,
    );
    if (!context.mounted) return;
    if (file == null) return;

    await showAdaptiveDialog(
      context: context,
      useRootNavigator: false,
      builder: (c) => SendFileDialog(
        files: [file],
        room: room,
        thread: thread,
        outerContext: context,
        onSent: scrollDownAfterSend,
      ),
    );
  }

  void sendImageFromGallery() async {
    // Use ImagePicker for native compression (instant, not slow Dart resize)
    final picker = ImagePicker();
    final files = await picker.pickMultiImage(
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 70,
    );
    if (files.isEmpty) return;

    if (!context.mounted) return;
    await showAdaptiveDialog(
      context: context,
      useRootNavigator: false,
      builder: (c) => SendFileDialog(
        files: files,
        room: room,
        thread: thread,
        outerContext: context,
        replyEvent: replyEvent,
        onClearReply: () {
          replyEvent = null;
        },
        onSent: scrollDownAfterSend,
      ),
    );
  }

  void openVideoCameraAction() async {
    // Make sure the textfield is unfocused before opening the camera
    FocusScope.of(context).requestFocus(FocusNode());
    final file = await ImagePicker().pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(minutes: 1),
    );
    if (!context.mounted) return;
    if (file == null) return;

    await showAdaptiveDialog(
      context: context,
      useRootNavigator: false,
      builder: (c) => SendFileDialog(
        files: [file],
        room: room,
        thread: thread,
        outerContext: context,
        onSent: scrollDownAfterSend,
      ),
    );
  }
}
