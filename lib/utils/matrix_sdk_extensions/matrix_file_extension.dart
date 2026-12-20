import 'dart:io';

import 'package:flutter/material.dart';

import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:matrix/matrix.dart';
import 'package:share_plus/share_plus.dart';
import 'package:universal_html/html.dart' as html;

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/size_string.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';

extension MatrixFileExtension on MatrixFile {
  void save(BuildContext context) async {
    if (PlatformInfos.isWeb) {
      _webDownload();
      return;
    }

    if (!PlatformInfos.isMobile) {
      final downloadPath = (await getSaveLocation(
        suggestedName: name,
        confirmButtonText: L10n.of(context).saveFile,
      ))?.path;
      if (!context.mounted) return;
      if (downloadPath == null) return;

      if (PlatformInfos.isDesktop) {
        final result = await showFutureLoadingDialog(
          context: context,
          future: () => File(downloadPath).writeAsBytes(bytes),
        );
        if (!context.mounted) return;
        if (result.error != null) return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L10n.of(context).fileHasBeenSavedAt(downloadPath)),
        ),
      );
      return;
    }

    // Mobiel: file_picker schrijft de bytes zelf weg en geeft een Uri terug.
    final uri = await FilePicker.saveFile(
      dialogTitle: L10n.of(context).saveFile,
      fileName: name,
      bytes: bytes,
      mimeType: mimeType,
    );
    if (!context.mounted) return;
    if (uri == null) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(L10n.of(context).fileHasBeenSavedAt(uri.toString())),
      ),
    );
  }

  FileType get filePickerFileType {
    if (this is MatrixImageFile) return FileType.image;
    if (this is MatrixAudioFile) return FileType.audio;
    if (this is MatrixVideoFile) return FileType.video;
    return FileType.any;
  }

  void _webDownload() {
    html.AnchorElement(
        href: html.Url.createObjectUrlFromBlob(html.Blob([bytes], mimeType)),
      )
      ..download = name
      ..click();
  }

  void share(BuildContext context) async {
    // Workaround for iPad from
    // https://github.com/fluttercommunity/plus_plugins/tree/main/packages/share_plus/share_plus#ipad
    final box = context.findRenderObject() as RenderBox?;

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: name, mimeType: mimeType)],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
    return;
  }

  MatrixFile get detectFileType {
    if (msgType == MessageTypes.Image) {
      return MatrixImageFile(bytes: bytes, name: name);
    }
    if (msgType == MessageTypes.Video) {
      return MatrixVideoFile(bytes: bytes, name: name);
    }
    if (msgType == MessageTypes.Audio) {
      return MatrixAudioFile(bytes: bytes, name: name);
    }
    return this;
  }

  String get sizeString => size.sizeString;
}
