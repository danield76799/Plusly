import 'package:flutter/foundation.dart';

import 'package:image/image.dart' as img;
import 'package:matrix/matrix.dart';

class MxcDownloadHttpException implements Exception {
  const MxcDownloadHttpException(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'MxcDownloadHttpException(HTTP $statusCode)';
}

final Map<String, Future<Uint8List>> _inFlightMxcDownloads = {};

Uint8List _cropCirclePng(Uint8List imageData) {
  final image = img.decodeImage(imageData);
  if (image == null) return imageData;
  return Uint8List.fromList(img.encodePng(img.copyCropCircle(image)));
}

extension ClientDownloadContentExtension on Client {
  Future<Uint8List> downloadMxcCached(
    Uri mxc, {
    num? width,
    num? height,
    bool isThumbnail = false,
    bool? animated,
    ThumbnailMethod? thumbnailMethod,
    bool rounded = false,
  }) {
    // To stay compatible with previous storeKeys:
    final cacheKey = isThumbnail
        // ignore: deprecated_member_use
        ? mxc.getThumbnail(
            this,
            width: width,
            height: height,
            animated: animated,
            method: thumbnailMethod,
          )
        : mxc;

    final inflightKey = '$clientName|$cacheKey|$rounded';
    final existing = _inFlightMxcDownloads[inflightKey];
    if (existing != null) return existing;

    final future = _downloadMxcCachedImpl(
      mxc,
      cacheKey: cacheKey,
      width: width,
      height: height,
      isThumbnail: isThumbnail,
      animated: animated,
      thumbnailMethod: thumbnailMethod,
      rounded: rounded,
    );
    _inFlightMxcDownloads[inflightKey] = future;
    future.whenComplete(() => _inFlightMxcDownloads.remove(inflightKey));
    return future;
  }

  Future<Uint8List> _downloadMxcCachedImpl(
    Uri mxc, {
    required Uri cacheKey,
    num? width,
    num? height,
    required bool isThumbnail,
    bool? animated,
    ThumbnailMethod? thumbnailMethod,
    required bool rounded,
  }) async {
    final cachedData = await database.getFile(cacheKey);
    if (cachedData != null) return cachedData;

    final httpUri = isThumbnail
        ? await mxc.getThumbnailUri(
            this,
            width: width,
            height: height,
            animated: animated,
            method: thumbnailMethod,
          )
        : await mxc.getDownloadUri(this);

    final response = await httpClient.get(
      httpUri,
      headers: accessToken == null
          ? null
          : {'authorization': 'Bearer $accessToken'},
    );
    if (response.statusCode != 200) {
      throw MxcDownloadHttpException(response.statusCode);
    }
    var imageData = response.bodyBytes;

    if (rounded) {
      imageData = await compute(_cropCirclePng, imageData);
    }

    await database.storeFile(cacheKey, imageData, 0);

    return imageData;
  }
}
