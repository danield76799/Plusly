import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:light_compressor_v2/light_compressor_v2.dart';
import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';

import 'package:Pulsly/utils/platform_infos.dart';

extension ResizeImage on XFile {
  static const int max = 1200;
  static const int quality = 40;

  /// Comprimeert de video met LightCompressor (hardware-transcoder) tot onder
  /// [maxBytes]. Valt bij fouten of timeout veilig terug op de originele bytes.
  Future<MatrixVideoFile> resizeVideo({int? maxBytes}) async {
    MediaInfo? mediaInfo;
    String? destinationPath;
    try {
      if (PlatformInfos.isMobile || PlatformInfos.isMacOS) {
        final targetMb = maxBytes != null
            ? (maxBytes / (1024 * 1024)).floor().clamp(1, 25)
            : 15;
        final result = await LightCompressor()
            .compressVideo(
              path: path,
              videoQuality: VideoQuality.medium,
              android: AndroidConfig(isSharedStorage: false),
              ios: IOSConfig(saveInGallery: false),
              video: Video(
                videoName: name.isNotEmpty ? name : 'video.mp4',
                targetSizeMb: targetMb,
              ),
            )
            .timeout(const Duration(seconds: 60));
        if (result is OnSuccess) {
          destinationPath = result.destinationPath;
        } else if (result is OnFailure) {
          Logs().w('LightCompressor failed: ${result.message}');
        }
        mediaInfo = await LightCompressor().getMediaInfo(
          destinationPath ?? path,
        );
      }
    } catch (e, s) {
      Logs().w('Error while compressing video', e, s);
      LightCompressor().cancelCompression();
    }

    Uint8List bytes;
    if (destinationPath != null) {
      try {
        bytes = await XFile(destinationPath).readAsBytes();
      } catch (e, s) {
        Logs().w('Unable to read compressed video, falling back to original', e, s);
        destinationPath = null;
        bytes = await readAsBytes();
      }
    } else {
      bytes = await readAsBytes();
    }

    return MatrixVideoFile(
      bytes: bytes,
      name: name.isNotEmpty ? name : 'video.mp4',
      mimeType: destinationPath != null
          ? (lookupMimeType(destinationPath) ?? 'video/mp4')
          : (mimeType ?? 'video/mp4'),
      width: mediaInfo?.width,
      height: mediaInfo?.height,
      duration: mediaInfo?.duration?.inMilliseconds,
    );
  }

  Future<MatrixImageFile?> getVideoThumbnail() async {
    if (!PlatformInfos.isMobile) return null;

    try {
      final thumbnailPath = await LightCompressor()
          .getVideoThumbnail(path)
          .timeout(const Duration(seconds: 10));
      final bytes = await XFile(thumbnailPath).readAsBytes();
      return MatrixImageFile(bytes: bytes, name: name);
    } catch (e, s) {
      Logs().w('Error while generating video thumbnail', e, s);
    }
    return null;
  }
}
