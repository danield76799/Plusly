import 'dart:typed_data';

import 'package:flutter/cupertino.dart' hide Image;
import 'package:flutter/material.dart';

import 'package:cross_file/cross_file.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/markdown.dart';
import 'package:mime/mime.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/bridge_utils.dart';
import 'package:Pulsly/utils/clean_exif.dart';
import 'package:Pulsly/utils/foreground_services.dart';
import 'package:Pulsly/utils/loading_snackbar_extension.dart';
import 'package:Pulsly/utils/localized_exception_extension.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/size_string.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/dialog_text_field.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/image_editor_dialog.dart';
import 'package:Pulsly/widgets/matrix.dart';
import 'package:Pulsly/widgets/whats_app_ticks.dart';
import '../../utils/resize_video.dart';
import '../../utils/resize_image.dart';
import '../../utils/share_event_log.dart';

// ignore: implementation_imports
// ignore: depend_on_referenced_packages

class SendFileDialog extends StatefulWidget {
  final Room room;
  final Thread? thread;
  final List<XFile> files;
  final BuildContext outerContext;
  final Event? replyEvent;
  final void Function()? onClearReply;
  final void Function()? onSent;

  const SendFileDialog({
    required this.room,
    required this.thread,
    required this.files,
    required this.outerContext,
    this.onClearReply,
    this.replyEvent,
    this.onSent,
    super.key,
  });

  @override
  SendFileDialogState createState() => SendFileDialogState();
}

class SendFileDialogState extends State<SendFileDialog> {
  bool compress = true;
  bool isSpoiler = false;
  bool isSending = false;

  /// Images smaller than 20kb don't need compression.
  static const int minSizeToCompress = 20 * 1000;

  final TextEditingController _labelTextController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Galerijvideo's worden standaard ongecomprimeerd verzonden. De
    // hardware-transcoder (LightCompressor) kan op HDR/HEVC-video's van
    // galerijen eindeloos hangen; met compressie uit werkt verzenden wel.
    // De schakelaar blijft beschikbaar voor grote video's.
    final heeftVideo = widget.files.any((file) {
      final mime = file.mimeType ?? lookupMimeType(file.path);
      return (mime ?? '').startsWith('video');
    });
    if (heeftVideo) compress = false;
  }

  void _openFullscreenPreview(Uint8List bytes, int index) {
    final theme = Theme.of(context);
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: L10n.of(context).close,
      barrierColor: Colors.black,
      pageBuilder: (dialogContext, _, _) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black54,
          foregroundColor: Colors.white,
          leading: IconButton(
            tooltip: L10n.of(dialogContext).close,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          actions: [
            IconButton(
              tooltip: L10n.of(dialogContext).edit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                editImage(index);
              },
            ),
          ],
        ),
        body: Center(
          child: InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Image.memory(bytes, fit: BoxFit.contain),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 12,
              right: 12,
              top: 8,
              bottom: MediaQuery.viewInsetsOf(dialogContext).bottom + 12,
            ),
            child: Row(
              children: [
                if (widget.files.length == 1)
                  Expanded(
                    child: TextField(
                      controller: _labelTextController,
                      style: const TextStyle(color: Colors.white),
                      minLines: 1,
                      maxLines: 3,
                      maxLength: 255,
                      decoration: InputDecoration(
                        hintText: L10n.of(dialogContext).optionalMessage,
                        hintStyle: const TextStyle(color: Colors.white60),
                        counterText: '',
                        filled: true,
                        fillColor: Colors.white12,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                const SizedBox(width: 8),
                IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: theme.sendButtonColor,
                    foregroundColor: theme.sendButtonIconColor,
                    padding: const EdgeInsets.all(12),
                  ),
                  tooltip: L10n.of(dialogContext).send,
                  icon: WhatsAppSendIcon(
                    color: theme.sendButtonIconColor,
                    size: 20,
                  ),
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    _send();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _send() async {
    final scaffoldMessenger = ScaffoldMessenger.of(widget.outerContext);
    final l10n = L10n.of(context);
    final errorBg = Theme.of(context).colorScheme.errorContainer;
    final errorFg = Theme.of(context).colorScheme.onErrorContainer;

    try {
      setState(() {
        isSending = true;
      });
      scaffoldMessenger.showLoadingSnackBar(l10n.prepareSendingAttachment);
      final clientConfig = await widget.room.client.getConfig();
      if (!mounted) return;
      final maxUploadSize = clientConfig.mUploadSize ?? 100 * 1000 * 1000;
    // Cap op 30MB voor video: houdt ruimte voor encryptie-overhead en blijft kijkbaar.

      // Vroege duidelijke melding: oncomprimeerbare bestanden die sowieso
      // te groot zijn, afvangen VÓÓR de upload. Voorheen leek het alsof
      // "er niets gebeurde" — de dialoog sloot, de upload faalde stil.
      // Video's krijgen hier nog een kans: die worden later progressief
      // gecomprimeerd (resizeVideo(maxBytes:)) zodat ze alsnog passen.
      for (final xfile in widget.files) {
        final path = xfile.path;
        final mimeType = xfile.mimeType ?? lookupMimeType(path);
        final isVideo = (mimeType ?? '').startsWith('video');
        if (isVideo) continue; // video -> compressie-pad hieronder
        final length = await xfile.length();
        if (!mounted) return;
        if (length > maxUploadSize) {
          scaffoldMessenger.clearSnackBars();
          scaffoldMessenger.showSnackBar(
            SnackBar(
              backgroundColor: Theme.of(context).colorScheme.errorContainer,
              content: Text(
                l10n.fileIsTooBigForServer(
                  formatFileSizeHuman(maxUploadSize),
                ),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
                textAlign: TextAlign.center,
              ),
              duration: const Duration(seconds: 6),
            ),
          );
          return;
        }
      }

      if (mounted) {
        Navigator.of(context, rootNavigator: false).pop();
      }

      // Upload overleeft wegdrukken: foreground-service aan vóór compressie
      // (video-compressie duurt lang) en uit in finally — ook bij falen.
      await ForegroundServices.startService('send_files');

      // Galerie-verzending is actief uitgezet: `dm.filament.gallery`-events
      // werden door brugrooms (WhatsApp, Telegram, Signal, ...) afgewezen met
      // "failed to convert message: unsupported message type dm.filament.
      // gallery", ook als Plusly dacht dat de kamer geen brugkamer was.
      // Per bestand versturen werkt in Matrix, brug- en groepschats.
      // (Het `_sendGallery`-pad blijft beschikbaar voor dedicated Matrix-rooms
      // wanneer bridge-detectie 100% betrouwbaar kan worden.)
      // `_sendGallery` stays defined for future use.
      for (final xfile in widget.files) {
        MatrixFile file;
        MatrixImageFile? thumbnail;
        final length = await xfile.length();
        final path = xfile.path;
        final mimeType = xfile.mimeType ?? lookupMimeType(path);
        final name = xfile.name.isNotEmpty
            ? xfile.name
            : "file.${mimeType?.split('/').last ?? 'bin'}";

        // If file is a video, shrink it — maar alleen als dat nodig is.
        // Elke video >20 KB door de hardware-transcoder halen kost tijd en
        // kan op galerijvideo's (HDR/HEVC) mislukken; voor een video die al
        // onder de uploadlimiet zit, is ongewijzigd verzenden sneller en
        // betrouwbaarder.
        final effectiveMax = (maxUploadSize > 30 * 1000 * 1000 ? 30 * 1000 * 1000 : maxUploadSize);
        final videoNeedsCompression = length > effectiveMax;
        if (PlatformInfos.isMobile &&
            mimeType != null &&
            mimeType.startsWith('video') &&
            videoNeedsCompression &&
            compress) {
          scaffoldMessenger.showLoadingSnackBar(l10n.compressVideo);
          ShareEventLog().add('share_video-compressie', {
            'bytes': length,
            'max': effectiveMax,
            'pad': path.substring(0, path.length.clamp(0, 50)),
          });
          file = await xfile.resizeVideo(maxBytes: effectiveMax);
          ShareEventLog().add('share_video-klaar', {'bytes': file.bytes.length});
        } else if (mimeType != null &&
            mimeType.startsWith('video') &&
            !videoNeedsCompression) {
          // Geen onnodige transcode: lees de oorspronkelijke video direct.
          if (length > maxUploadSize) {
            throw FileTooBigMatrixException(length, maxUploadSize);
          }
          file = MatrixVideoFile(
            bytes: await xfile.readAsBytes(),
            name: name,
            mimeType: mimeType,
          );
        } else if (mimeType != null &&
            mimeType.startsWith('image') &&
            length > minSizeToCompress &&
            compress) {
          // Resize image before upload (much faster sending)
          // EXIF wordt automatisch verwijderd tijdens resize + JPEG encode
          scaffoldMessenger.showLoadingSnackBar(l10n.compress);
          final resizedImage = await ImageResizer.resizeImage(xfile);
          if (resizedImage != null) {
            file = resizedImage;
          } else {
            // Resize faalde, gebruik origineel
            file = MatrixFile(
              bytes: await xfile.readAsBytes(),
              name: name,
              mimeType: mimeType,
            ).detectFileType;
          }
        } else if (mimeType != null &&
            mimeType.startsWith('image') &&
            AppSettings.cleanExif.value) {
          // Alleen EXIF verwijderen als we NIET al gecomprimeerd hebben
          if (length > maxUploadSize) {
            throw FileTooBigMatrixException(length, maxUploadSize);
          }

          scaffoldMessenger.showLoadingSnackBar(l10n.prepareSendingAttachment);
          try {
            file = MatrixFile(
              bytes: Uint8List.fromList(
                ExifCleaner.removeExifData(await xfile.readAsBytes()),
              ),
              name: name,
              mimeType: mimeType,
            ).detectFileType;
          } catch (e) {
            // Exif clean faalde, gebruik origineel
            Logs().w('EXIF cleanup failed, using original', e);
            file = MatrixFile(
              bytes: await xfile.readAsBytes(),
              name: name,
              mimeType: mimeType,
            ).detectFileType;
          }
        } else {
          if (length > maxUploadSize) {
            throw FileTooBigMatrixException(length, maxUploadSize);
          }

          // Else we just create a MatrixFile
          file = MatrixFile(
            bytes: await xfile.readAsBytes(),
            name: name,
            mimeType: mimeType,
          ).detectFileType;
        }

        if (file.bytes.length > maxUploadSize) {
          throw FileTooBigMatrixException(length, maxUploadSize);
        }

        // Video thumbnail alleen genereren als expliciet gewenst (bespaart tijd)
        if (PlatformInfos.isMobile &&
            mimeType != null &&
            mimeType.startsWith('video') &&
            compress) {
          try {
            scaffoldMessenger.showLoadingSnackBar(
              l10n.generatingVideoThumbnail,
            );
            thumbnail = await xfile.getVideoThumbnail();
          } catch (e) {
            Logs().e("Failed to generate video thumbnail", e);
            ShareEventLog().add('share_thumbnail-fout', {
              'fout': '$e',
              'type': e.runtimeType.toString(),
            });
            if (mounted) {
              scaffoldMessenger.showLoadingSnackBar(
                e.toLocalizedString(context),
              );
            }
          }
        }

        if (widget.files.length > 1) {
          scaffoldMessenger.showLoadingSnackBar(
            l10n.sendingAttachmentCountOfCount(
              widget.files.indexOf(xfile) + 1,
              widget.files.length,
            ),
          );
        } else {
          scaffoldMessenger.clearSnackBars();
        }

        if (!mounted) return;
        final label = _labelTextController.text.trim();
        final extraContent = <String, dynamic>{};

        if (label.isNotEmpty) {
          extraContent['body'] = label;
          final html = markdown(
            label,
            getEmotePacks: () =>
                widget.room.getImagePacksFlat(ImagePackUsage.emoticon),
            getMention: widget.room.getMention,
            convertLinebreaks: Matrix.of(
              context,
            ).client.convertLinebreaksInFormatting,
          );

          // if the decoded html is the same as the body, there is no need in sending a formatted message
          if (HtmlUnescape().convert(
                html.replaceAll(RegExp(r'<br />\n?'), '\n'),
              ) !=
              label) {
            extraContent['format'] = 'org.matrix.custom.html';
            extraContent['formatted_body'] = html;
          }
        }

        if (widget.replyEvent != null) {
          extraContent['m.relates_to'] = {
            'm.in_reply_to': {'event_id': widget.replyEvent!.eventId},
          };
        }

        if (isSpoiler) {
          extraContent['org.matrix.msc4193.spoiler'] = true;
        }

        widget.onClearReply?.call();

        try {
          await widget.room.sendFileEvent(
            file,
            thumbnail: thumbnail,
            shrinkImageMaxDimension: compress ? 1600 : null,
            extraContent: extraContent,
            threadLastEventId:
                widget.thread?.lastEvent?.eventId ??
                widget.thread?.rootEvent.eventId,
            threadRootEventId: widget.thread?.rootEvent.eventId,
          );
          widget.onSent?.call();
        } on MatrixException catch (e) {
          final retryAfterMs = e.retryAfterMs;
          if (e.error != MatrixError.M_LIMIT_EXCEEDED || retryAfterMs == null) {
            rethrow;
          }
          final retryAfterDuration = Duration(
            milliseconds: retryAfterMs + 1000,
          );

          scaffoldMessenger.showSnackBar(
            SnackBar(
              content: Text(
                l10n.serverLimitReached(retryAfterDuration.inSeconds),
              ),
            ),
          );
          await Future.delayed(retryAfterDuration);

          scaffoldMessenger.showLoadingSnackBar(l10n.sendingAttachment);

          await widget.room.sendFileEvent(
            file,
            thumbnail: thumbnail,
            shrinkImageMaxDimension: compress ? 1600 : null,
            extraContent: extraContent,
            threadLastEventId:
                widget.thread?.lastEvent?.eventId ??
                widget.thread?.rootEvent.eventId,
            threadRootEventId: widget.thread?.rootEvent.eventId,
          );
        }
      }
      scaffoldMessenger.clearSnackBars();
    } catch (e) {
      // Leg vast wat er misging: bij een share-fout is dit het enige spoor.
      // De snackbar hieronder is vluchtig; deze regel blijft staan.
      ShareEventLog().add('share_verzend-fout', {
        'fout': '$e',
        'type': e.runtimeType.toString(),
      });
      Logs().e('error on send', e);
      if (mounted) {
        setState(() {
          isSending = false;
        });
      }
      scaffoldMessenger.clearSnackBars();
      final errorText = widget.outerContext.mounted
          ? e.toLocalizedString(widget.outerContext)
          : e.toString();
      scaffoldMessenger.showSnackBar(
        SnackBar(
          backgroundColor: errorBg,
          closeIconColor: errorFg,
          content: Text(
            errorText,
            style: TextStyle(color: errorFg),
          ),
          duration: const Duration(seconds: 30),
          showCloseIcon: true,
        ),
      );
      rethrow;
    } finally {
      await ForegroundServices.stopService('send_files');
    }

    return;
  }

  Future<String> _calcCombinedFileSize() async {
    final lengths = await Future.wait(
      widget.files.map((file) => file.length()),
    );
    return lengths.fold<double>(0, (p, length) => p + length).sizeString;
  }

  void editImage(int index) async {
    final file = widget.files[index];
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final edited = await showImageEditor(
      context: context,
      byteArray: bytes,
    );
    if (!mounted) return;
    if (edited == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(L10n.of(context).imageEditFailed)));
      return;
    }
    setState(() {
      widget.files[index] = XFile.fromData(
        edited,
        mimeType: file.mimeType,
        name: file.name,
        path: file.path,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    var sendStr = L10n.of(context).sendFile;
    final uniqueFileType = widget.files
        .map((file) => file.mimeType ?? lookupMimeType(file.name))
        .map((mimeType) => mimeType?.split('/').first)
        .toSet()
        .singleOrNull;

    final fileName = widget.files.length == 1
        ? widget.files.single.name
        : L10n.of(context).countFiles(widget.files.length);
    final fileTypes = widget.files
        .map((file) => file.name.split('.').last)
        .toSet()
        .join(', ')
        .toUpperCase();

    if (uniqueFileType == 'image') {
      if (widget.files.length == 1) {
        sendStr = L10n.of(context).sendImage;
      } else {
        sendStr = L10n.of(context).sendImages(widget.files.length);
      }
    } else if (uniqueFileType == 'audio') {
      sendStr = L10n.of(context).sendAudio;
    } else if (uniqueFileType == 'video') {
      sendStr = L10n.of(context).sendVideo;
    }

    final compressionSupported =
        uniqueFileType != 'video' || PlatformInfos.isMobile;

    return FutureBuilder<String>(
      future: _calcCombinedFileSize(),
      builder: (context, snapshot) {
        final sizeString =
            snapshot.data ?? L10n.of(context).calculatingFileSize;

        return AlertDialog.adaptive(
          title: Text(sendStr),
          content: SizedBox(
            width: 256,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  if (uniqueFileType == 'image')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: SizedBox(
                        height: 256,
                        child: Center(
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: widget.files.length,
                            scrollDirection: Axis.horizontal,
                            itemBuilder: (context, i) => Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: Material(
                                borderRadius: BorderRadius.circular(
                                  AppConfig.borderRadius / 2,
                                ),
                                color: Colors.black,
                                clipBehavior: Clip.hardEdge,
                                child: FutureBuilder(
                                  future: widget.files[i].readAsBytes(),
                                  builder: (context, snapshot) {
                                    final bytes = snapshot.data;
                                    if (bytes == null) {
                                      return const Center(
                                        child:
                                            CircularProgressIndicator.adaptive(),
                                      );
                                    }
                                    if (snapshot.error != null) {
                                      Logs().w(
                                        'Unable to preview image',
                                        snapshot.error,
                                        snapshot.stackTrace,
                                      );
                                      return const Center(
                                        child: SizedBox(
                                          width: 256,
                                          height: 256,
                                          child: Icon(
                                            Icons.broken_image_outlined,
                                            size: 64,
                                          ),
                                        ),
                                      );
                                    }
                                    return Stack(
                                      children: [
                                        GestureDetector(
                                          onTap: () => _openFullscreenPreview(
                                            bytes,
                                            i,
                                          ),
                                          child: Image.memory(
                                            bytes,
                                            height: 256,
                                            width: widget.files.length == 1
                                                ? 256 - 36
                                                : null,
                                            fit: BoxFit.contain,
                                            errorBuilder: (context, e, s) {
                                              Logs().w(
                                                'Unable to preview image',
                                                e,
                                                s,
                                              );
                                              return const Center(
                                                child: SizedBox(
                                                  width: 256,
                                                  height: 256,
                                                  child: Icon(
                                                    Icons.broken_image_outlined,
                                                    size: 64,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        Positioned(
                                          left: 8,
                                          bottom: 8,
                                          child: IconButton.filledTonal(
                                            tooltip: L10n.of(context).fullscreen,
                                            onPressed: () =>
                                                _openFullscreenPreview(
                                                  bytes,
                                                  i,
                                                ),
                                            icon: const Icon(
                                              Icons.fullscreen,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          right: 8,
                                          bottom: 8,
                                          child: IconButton.filledTonal(
                                            onPressed: () => editImage(i),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (uniqueFileType != 'image')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: Row(
                        children: [
                          Icon(
                            uniqueFileType == null
                                ? Icons.description_outlined
                                : uniqueFileType == 'video'
                                ? Icons.video_file_outlined
                                : uniqueFileType == 'audio'
                                ? Icons.audio_file_outlined
                                : Icons.description_outlined,
                            size: 32,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '$sizeString - $fileTypes',
                                  style: theme.textTheme.labelSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (widget.files.length == 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: DialogTextField(
                        controller: _labelTextController,
                        labelText: L10n.of(context).optionalMessage,
                        minLines: 1,
                        maxLines: 3,
                        maxLength: 255,
                        counterText: '',
                      ),
                    ),
                  // Workaround for SwitchListTile.adaptive crashes in CupertinoDialog
                  if ({'image', 'video'}.contains(uniqueFileType))
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if ({
                          TargetPlatform.iOS,
                          TargetPlatform.macOS,
                        }.contains(theme.platform))
                          CupertinoSwitch(
                            value: compressionSupported && compress,
                            onChanged: compressionSupported
                                ? (v) => setState(() => compress = v)
                                : null,
                          )
                        else
                          Switch.adaptive(
                            value: compressionSupported && compress,
                            onChanged: compressionSupported
                                ? (v) => setState(() => compress = v)
                                : null,
                          ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    L10n.of(context).compress,
                                    style: theme.textTheme.titleMedium,
                                    textAlign: TextAlign.left,
                                  ),

                  // Galerij: meerdere bestanden als één bericht. Experimenteel
                  // — clients die MSC4274 niet kennen tonen het als één
                  // onbekend bestand.
                  if (widget.files.length > 1)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Switch.adaptive(
                          value: AppSettings.useGalleries.value &&
                              !isBridgeRoom(widget.room),
                          onChanged: isBridgeRoom(widget.room)
                              ? null
                              : (v) async {
                                  await AppSettings.useGalleries.setItem(v);
                                  if (!mounted) return;
                                  setState(() {});
                                },
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                L10n.of(context).sendAsGallery,
                                style: theme.textTheme.titleMedium,
                                textAlign: TextAlign.left,
                              ),
                              Text(
                                isBridgeRoom(widget.room)
                                    ? L10n.of(context).sendAsGalleryUnsupported
                                    : L10n.of(context).sendAsGalleryDescription,
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                                ],
                              ),
                              if (!compress)
                                Text(
                                  ' ($sizeString)',
                                  style: theme.textTheme.labelSmall,
                                ),
                              if (!compressionSupported)
                                Text(
                                  L10n.of(context).notSupportedOnThisDevice,
                                  style: theme.textTheme.labelSmall,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  if ({'image', 'video'}.contains(uniqueFileType))
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Switch.adaptive(
                            value: isSpoiler,
                            onChanged: (v) => setState(() => isSpoiler = v),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              L10n.of(context).markAsSpoiler,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            if (!isSending)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24.0),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(context, rootNavigator: false).pop(),
                child: Text(L10n.of(context).cancel),
              ),
            if (!isSending)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.sendButtonColor,
                  foregroundColor: theme.sendButtonIconColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24.0),
                  ),
                ),
                onPressed: _send,
                icon: WhatsAppSendIcon(
                  color: theme.sendButtonIconColor,
                  size: 18,
                ),
                label: Text(L10n.of(context).send),
              ),
            if (isSending) const CircularProgressIndicator.adaptive(),
          ],
        );
      },
    );
  }
}
