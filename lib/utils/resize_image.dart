import 'dart:io';
import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:image/image.dart' as img;
import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_compress/video_compress.dart';

import 'package:Pulsly/utils/platform_infos.dart';

/// Helper class to resize images before upload
class ImageResizer {
  /// Max dimension (width or height) for resized images
  /// 1200px = goed genoeg voor chat, veel kleiner bestand
  static const int maxDimension = 1200;
  
  /// JPEG quality for resized images (0-100)
  /// 70 = snellere encoding, nog steeds goede kwaliteit voor chat
  static const int quality = 70;

  /// Resize an image file if it's an image, returning a MatrixImageFile
  /// Returns null if the file is not an image
  static Future<MatrixImageFile?> resizeImage(XFile xfile) async {
    final mimeType = xfile.mimeType ?? lookupMimeType(xfile.path);
    if (mimeType == null || !mimeType.startsWith('image')) {
      return null;
    }

    try {
      final bytes = await xfile.readAsBytes();
      final image = img.decodeImage(Uint8List.fromList(bytes));
      
      if (image == null) {
        return null;
      }

      // Check if resize is needed
      if (image.width <= maxDimension && image.height <= maxDimension) {
        // No resize needed, return original directly (skip MatrixImageFile.create)
        return null; // Let caller use original file directly
      }

      // Calculate new dimensions maintaining aspect ratio
      var newWidth = image.width;
      var newHeight = image.height;
      
      if (image.width > image.height) {
        if (image.width > maxDimension) {
          newWidth = maxDimension;
          newHeight = (image.height * maxDimension / image.width).round();
        }
      } else {
        if (image.height > maxDimension) {
          newHeight = maxDimension;
          newWidth = (image.width * maxDimension / image.height).round();
        }
      }

      // Resize the image
      final resized = img.copyResize(
        image,
        width: newWidth,
        height: newHeight,
        interpolation: img.Interpolation.linear,
      );

      // Encode as JPEG with compression
      final resizedBytes = img.encodeJpg(resized, quality: quality);

      try {
        return await MatrixImageFile.create(
          bytes: Uint8List.fromList(resizedBytes),
          name: xfile.name,
          mimeType: 'image/jpeg', // Always output as JPEG for size
        );
      } catch (e) {
        // MatrixImageFile.create faalde, fallback naar eenvoudige MatrixFile
        Logs().w('MatrixImageFile.create failed, using MatrixFile', e);
        return MatrixImageFile(
          bytes: Uint8List.fromList(resizedBytes),
          name: xfile.name,
          mimeType: 'image/jpeg',
        );
      }
    } catch (e) {
      // If resize fails, return null to let caller handle it
      return null;
    }
  }
}

/// Video-hulpjes voor de verhaal- en verzendstromen (uit FluffyChat
/// overgenomen): comprimeer de video en maak er een thumb bij.
extension MatrixFileVideoExtension on MatrixFile {
  Future<MatrixVideoFile> resizeVideo() async {
    final tmpDir = await getTemporaryDirectory();
    final tmpFile = File('${tmpDir.path}/$name');
    MediaInfo? mediaInfo;
    await tmpFile.writeAsBytes(bytes);
    try {
      // Gooit bijv. een fout op Android SDK < 18; dan valt de originele
      // video terug.
      mediaInfo = await VideoCompress.compressVideo(tmpFile.path);
    } catch (e, s) {
      Logs().w('Video comprimeren mislukt', e, s);
    }
    return MatrixVideoFile(
      bytes: (await mediaInfo?.file?.readAsBytes()) ?? bytes,
      name: name,
      mimeType: mimeType,
      width: mediaInfo?.width,
      height: mediaInfo?.height,
      duration: mediaInfo?.duration?.round(),
    );
  }

  Future<MatrixImageFile?> getVideoThumbnail() async {
    if (!PlatformInfos.isMobile) return null;
    final tmpDir = await getTemporaryDirectory();
    final tmpFile = File('${tmpDir.path}/$name');
    if (await tmpFile.exists() == false) {
      await tmpFile.writeAsBytes(bytes);
    }
    try {
      final thumb = await VideoCompress.getByteThumbnail(tmpFile.path);
      if (thumb == null) return null;
      return MatrixImageFile(
        bytes: thumb,
        name: name,
      );
    } catch (e, s) {
      Logs().w('Video-thumbnail maken mislukt', e, s);
    }
    return null;
  }
}