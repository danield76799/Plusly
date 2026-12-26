import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat/events/contact_bubble.dart';
import 'package:Pulsly/pages/chat/events/gallery_content.dart';
import 'package:Pulsly/pages/chat/events/poll_content.dart';
import 'package:Pulsly/pages/chat/events/redacted_content.dart';
import 'package:Pulsly/pages/chat/events/video_player.dart';
import 'package:Pulsly/utils/adaptive_bottom_sheet.dart';
import 'package:Pulsly/utils/contacts_service.dart';
import 'package:Pulsly/utils/date_time_extension.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:Pulsly/utils/poll_events.dart';
import 'package:Pulsly/widgets/avatar.dart';
import 'package:Pulsly/widgets/matrix.dart';
import '../../../utils/platform_infos.dart';
import '../../../utils/url_launcher.dart';
import 'audio_player.dart';
import 'cute_events.dart';
import 'html_message.dart';
import 'image_bubble.dart';
import 'map_bubble.dart';
import 'message_download_content.dart';

class MessageContent extends StatelessWidget {
  final Event event;
  final Color textColor;
  final Color linkColor;
  final void Function(Event)? onInfoTab;
  final BorderRadius borderRadius;
  final Timeline timeline;
  final bool selectable;

  final bool loadMedia;
  final void Function()? onLoadMedia;

  /// Horizontale marge van de berichttekst, los van de bubbel.
  ///
  /// De bubbelvarianten hebben een eigen marge (de standaardvariant 10dp,
  /// de legacy- en moderne variant geen), dus de tekstmarge verschilt per
  /// variant. Het doel is altijd 16dp tussen tekst en bubbelrand: 26dp
  /// (16 extra) liet korte berichten lost lijken, 10dp (0 extra) stond de
  /// tekst te krap tegen de rand.
  final double textPadding;
  final Widget? imageStatusOverlay;

  const MessageContent(
    this.event, {
    this.onInfoTab,
    super.key,
    required this.timeline,
    required this.textColor,
    required this.linkColor,
    required this.borderRadius,
    this.selectable = false,
    this.loadMedia = false,
    this.onLoadMedia,
    this.textPadding = 16,
    this.imageStatusOverlay,
  });

  /// Bewaart het gedeelde contact in het telefoonboek van het toestel.
  Future<void> _saveContact(
    BuildContext context,
    ContactDetails contact,
  ) async {
    final l10n = L10n.of(context);
    final opgeslagen = await ContactsService.saveContact(
      displayName: contact.displayName,
      phones: contact.phones,
      emails: contact.emails,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          opgeslagen ? l10n.contactSaved : l10n.contactSaveFailed,
        ),
      ),
    );
  }

  /// Start een een-op-een-chat met het contact (als er een Matrix-ID
  /// bekend is).
  Future<void> _startChatWith(BuildContext context, String matrixId) async {
    try {
      final client = Matrix.of(context).client;
      final roomId = await client.startDirectChat(matrixId);
      if (!context.mounted) return;
      await Navigator.of(context).maybePop();
      GoRouter.of(context).go('/rooms/$roomId');
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  void _verifyOrRequestKey(BuildContext context) async {
    final l10n = L10n.of(context);
    if (event.content['can_request_session'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(event.calcLocalizedBodyFallback(MatrixLocals(l10n))),
        ),
      );
      return;
    }
    final client = Matrix.of(context).client;
    if (client.isUnknownSession && client.encryption!.crossSigning.enabled) {
      final success = await context.push('/backup');
      if (success != true) return;
    }
    event.requestKey();
    final sender = event.senderFromMemoryOrFallback;
    await showAdaptiveBottomSheet(
      context: context,
      builder: (context) => Scaffold(
        appBar: AppBar(
          leading: CloseButton(onPressed: Navigator.of(context).pop),
          title: Text(
            l10n.whyIsThisMessageEncrypted,
            style: const TextStyle(fontSize: 16),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Avatar(
                  mxContent: sender.avatarUrl,
                  name: sender.calcDisplayname(),
                  presenceUserId: sender.stateKey,
                  client: event.room.client,
                ),
                title: Text(sender.calcDisplayname()),
                subtitle: Text(event.originServerTs.localizedTime(context)),
                trailing: const Icon(Icons.lock_outlined),
              ),
              const Divider(),
              Text(event.calcLocalizedBodyFallback(MatrixLocals(l10n))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // De app-brede tekstschaal zit op de MediaQuery (lib/utils/app_text_scale.dart);
    // hier alleen nog de BERICHtmaat. De factor hier ook vermenigvuldigen zou
    // dubbel schalen.
    final fontSize = AppSettings.messageFontSize.value;
    final buttonTextColor = textColor;
    switch (event.type) {
      case EventTypes.Message:
      case EventTypes.Encrypted:
      case EventTypes.Sticker:
      case PollEvents.pollStart:
        // temporary solution
        switch (event.messageType) {
          case galleryMessageType:
            if (event.redacted) continue textmessage;
            return GalleryContent(
              event,
              timeline: timeline,
              textColor: textColor,
              linkColor: linkColor,
              selectable: selectable,
              loadMedia: loadMedia,
              onLoadMedia: onLoadMedia,
            );
          case MessageTypes.Poll:
            if (event.redacted) continue textmessage;
            return PollWidget(
              event,
              color: textColor,
              linkColor: linkColor,
              fontSize: fontSize,
              timeline: timeline,
            );
          case MessageTypes.Image:
          case MessageTypes.Sticker:
            if (event.redacted) continue textmessage;
            // Detect animated GIFs so we request the animated (full-size)
            // variant and let Flutter play the animation instead of a single
            // static frame.
            final mimeType =
                event.infoMap.tryGet<String>('mimetype')?.toLowerCase() ?? '';
            final isAnimatedGif = mimeType.contains('gif');
            final maxSize = event.messageType == MessageTypes.Sticker
                ? 128.0 * AppSettings.stickerScale.value
                : event.messageType == MessageTypes.Image
                    ? 512.0
                    : 256.0;
            final w = event.content
                .tryGetMap<String, Object?>('info')
                ?.tryGet<int>('w');
            final h = event.content
                .tryGetMap<String, Object?>('info')
                ?.tryGet<int>('h');
            var imageWidth = maxSize;
            var fit = event.messageType == MessageTypes.Sticker
                ? BoxFit.contain
                : BoxFit.cover;
            if (w != null && h != null) {
              fit = BoxFit.contain;
              if (w > h) {
                imageWidth = maxSize;
              } else {
                imageWidth = max(32, maxSize * (w / h));
              }
            }
            // Ensure the bubble is wide enough for text content
            // when there's a file description below the image.
            final hasDescription = event.fileDescription != null;
            const minBubbleWidth = 180.0;
            final bubbleWidth = hasDescription
                ? max(minBubbleWidth, imageWidth)
                : imageWidth;
            return ImageBubble(
              event,
              width: bubbleWidth,
              imageWidth: imageWidth,
              fit: fit,
              borderRadius: borderRadius,
              timeline: timeline,
              textColor: textColor,
              linkColor: linkColor,
              animated: isAnimatedGif,
              loadMedia: loadMedia,
              onLoadMedia: onLoadMedia,
              statusOverlay: imageStatusOverlay,
            );
          case CuteEventContent.eventType:
            return CuteContent(event);
          case MessageTypes.Audio:
            if (PlatformInfos.isMobile ||
                PlatformInfos.isMacOS ||
                PlatformInfos.isWeb ||
                // Plusly is not being built for snap, so enable this.
                PlatformInfos.isLinux) {
              return AudioPlayerWidget(
                event,
                color: textColor,
                linkColor: linkColor,
                fontSize: fontSize,
              );
            }
            return MessageDownloadContent(
              event,
              textColor: textColor,
              linkColor: linkColor,
            );
          case MessageTypes.Video:
            return EventVideoPlayer(
              event,
              textColor,
              linkColor,
              timeline: timeline,
              borderRadius: borderRadius,
              loadThumbnail: loadMedia,
            );
          case MessageTypes.File:
            return MessageDownloadContent(
              event,
              textColor: textColor,
              linkColor: linkColor,
            );

          case MessageTypes.Text:
          case MessageTypes.Notice:
          case MessageTypes.Emote:
            if (AppSettings.renderHtml.value &&
                !event.redacted &&
                event.isRichMessage) {
              var html = AppSettings.renderHtml.value && event.isRichMessage
                  ? event.formattedText
                  : event.text.replaceAll('<', '&lt;').replaceAll('>', '&gt;');
              if (event.messageType == MessageTypes.Emote) {
                html = '* $html';
              }
              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: textPadding,
                  vertical: 2,
                ),
                child: HtmlMessage(
                  html: html,
                  textColor: textColor,
                  room: event.room,
                  selectable: selectable,
                  fontSize:
                      AppSettings.messageFontSize.value,
                  linkStyle: TextStyle(
                    color: linkColor,
                    fontSize:
                        AppSettings.messageFontSize.value,
                    decoration: TextDecoration.underline,
                    decorationColor: linkColor,
                  ),
                  onOpen: (url) => UrlLauncher(context, url.url).launchUrl(),
                  onCopy: () {
                    Clipboard.setData(ClipboardData(text: event.body));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(L10n.of(context).copiedToClipboard),
                      ),
                    );
                  },
                ),
              );
            }
            // else we fall through to the normal message rendering
            continue textmessage;
          case MessageTypes.BadEncrypted:
          case EventTypes.Encrypted:
            return _ButtonContent(
              textColor: buttonTextColor,
              onPressed: () => _verifyOrRequestKey(context),
              icon: '🔒',
              label: L10n.of(context).encrypted,
              fontSize: fontSize,
            );
          case contactMessageType:
            final contact = ContactDetails.fromEvent(event);
            if (contact == null) continue textmessage;
            return ContactBubble(
              contact: contact,
              onStartChat: (matrixId) => _startChatWith(context, matrixId),
              onSaveContact: (contact) => _saveContact(context, contact),
            );
          case MessageTypes.Location:
            final geoUri = Uri.tryParse(
              event.content.tryGet<String>('geo_uri')!,
            );
            if (geoUri != null && geoUri.scheme == 'geo') {
              final latlong = geoUri.path
                  .split(';')
                  .first
                  .split(',')
                  .map((s) => double.tryParse(s))
                  .toList();
              if (latlong.length == 2 &&
                  latlong.first != null &&
                  latlong.last != null) {
                return MapBubble(
                  latitude: latlong.first!,
                  longitude: latlong.last!,
                  geoUri: geoUri,
                );
              }
            }
            continue textmessage;
          case MessageTypes.None:
          textmessage:
          default:
            if (event.redacted) {
              return EventRedactedContent(
                event: event,
                textColor: buttonTextColor,
                fontSize: fontSize,
              );
            }
            // WhatsApp-stijl: een bericht dat ALLEEN uit emoji's bestaat
            // (ongeacht hoeveel) wordt groot getoond. De SDK telt emotes
            // al; de bovengrens van 3 liet "🎉🎉🎉🎉" klein — die weg.
            final bigEmotes = event.onlyEmotes && event.numberEmotes > 0;
            final rawMessageText = event.calcLocalizedBodyFallback(
              MatrixLocals(L10n.of(context)),
              hideReply: true,
            );
            final messageText = event.inReplyToEventId() != null
                ? rawMessageText.replaceFirst(
                    RegExp(r'^(?:>[^\n]*\n)+\s*'),
                    '',
                  )
                : rawMessageText;
            // WhatsApp-style line-height: keep text on a tight 1.2 line
            // so multi-line messages stay compact, not airy.
            final messageStyle = TextStyle(
              color: textColor,
              fontSize: bigEmotes ? fontSize * 5 : fontSize,
              height: 1.2,
              decoration: event.redacted ? TextDecoration.lineThrough : null,
            );
            final messageLinkStyle = TextStyle(
              color: linkColor,
              fontSize: fontSize,
              height: 1.2,
              decoration: TextDecoration.underline,
              decorationColor: linkColor,
            );
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: textPadding),
              child: selectable
                  ? SelectableLinkify(
                      text: messageText,
                      textScaleFactor: MediaQuery.textScalerOf(
                        context,
                      ).scale(1),
                      style: messageStyle,
                      options: const LinkifyOptions(humanize: false),
                      linkStyle: messageLinkStyle,
                      onOpen: (url) =>
                          UrlLauncher(context, url.url).launchUrl(),
                    )
                  : Linkify(
                      text: messageText,
                      textScaleFactor: MediaQuery.textScalerOf(
                        context,
                      ).scale(1),
                      style: messageStyle,
                      options: const LinkifyOptions(humanize: false),
                      linkStyle: messageLinkStyle,
                      onOpen: (url) =>
                          UrlLauncher(context, url.url).launchUrl(),
                    ),
            );
        }
      case EventTypes.CallInvite:
        return FutureBuilder<User?>(
          future: event.fetchSenderUser(),
          builder: (context, snapshot) {
            return _ButtonContent(
              label: L10n.of(context).startedACall(
                snapshot.data?.calcDisplayname() ??
                    event.senderFromMemoryOrFallback.calcDisplayname(),
              ),
              icon: '📞',
              textColor: buttonTextColor,
              onPressed: () => onInfoTab!(event),
              fontSize: fontSize,
            );
          },
        );
      default:
        return FutureBuilder<User?>(
          future: event.fetchSenderUser(),
          builder: (context, snapshot) {
            return _ButtonContent(
              label: L10n.of(context).userSentUnknownEvent(
                snapshot.data?.calcDisplayname() ??
                    event.senderFromMemoryOrFallback.calcDisplayname(),
                event.type,
              ),
              icon: 'ℹ️',
              textColor: buttonTextColor,
              onPressed: () => onInfoTab!(event),
              fontSize: fontSize,
            );
          },
        );
    }
  }
}

class _ButtonContent extends StatelessWidget {
  final void Function() onPressed;
  final String label;
  final String icon;
  final Color? textColor;
  final double fontSize;

  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.textColor,
    required this.onPressed,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        onTap: onPressed,
        child: Text(
          '$icon  $label',
          style: TextStyle(color: textColor, fontSize: fontSize),
        ),
      ),
    );
  }
}
