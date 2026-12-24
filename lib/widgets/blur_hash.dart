import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:blurhash_dart/blurhash_dart.dart' as b;
import 'package:image/image.dart' as image;

class BlurHash extends StatefulWidget {
  final double width;
  final double height;
  final String blurhash;
  final BoxFit fit;

  const BlurHash({
    super.key,
    String? blurhash,
    required this.width,
    required this.height,
    this.fit = BoxFit.cover,
  }) : blurhash = blurhash ?? 'LEHV6nWB2yk8pyo0adR*.7kCMdnj';

  static const int _maxCacheEntries = 100;
  static final Map<String, Uint8List> _cache = {};

  /// Clears cached blurhash thumbnails (e.g. on OS memory pressure).
  static void clearCache() => _cache.clear();

  @override
  State<BlurHash> createState() => _BlurHashState();
}

class _BlurHashState extends State<BlurHash> {
  Uint8List? _data;
  Future<Uint8List?>? _future;
  String? _cacheKey;

  static Future<Uint8List> getBlurhashData(BlurhashData blurhashData) async {
    final blurhash = b.BlurHash.decode(blurhashData.hsh);
    final img = blurhash.toImage(blurhashData.w, blurhashData.h);
    return Uint8List.fromList(image.encodePng(img));
  }

  (int, int) _targetDimensions() {
    final safeHeight =
        widget.height.isFinite && widget.height > 0 ? widget.height : 32.0;
    final safeWidth =
        widget.width.isFinite && widget.width > 0 ? widget.width : 32.0;
    final ratio = safeWidth / safeHeight;
    var width = 32;
    var height = 32;
    if (ratio > 1.0) {
      height = (width / ratio).round().clamp(1, 32);
    } else {
      width = (height * ratio).round().clamp(1, 32);
    }
    return (width, height);
  }

  void _initBlurhash() {
    final (width, height) = _targetDimensions();
    final key = '${widget.blurhash}_${width}_$height';
    if (key == _cacheKey && (_data != null || _future != null)) return;
    _cacheKey = key;

    final cached = BlurHash._cache.remove(key);
    if (cached != null) {
      BlurHash._cache[key] = cached;
      _data = cached;
      _future = null;
      return;
    }

    _data = null;
    _future = compute(
      getBlurhashData,
      BlurhashData(hsh: widget.blurhash, w: width, h: height),
    ).then((bytes) {
      BlurHash._cache.remove(key);
      BlurHash._cache[key] = bytes;
      while (BlurHash._cache.length > BlurHash._maxCacheEntries) {
        BlurHash._cache.remove(BlurHash._cache.keys.first);
      }
      if (_cacheKey == key) {
        _data = bytes;
      }
      return bytes;
    });
  }

  @override
  void initState() {
    super.initState();
    _initBlurhash();
  }

  @override
  void didUpdateWidget(BlurHash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.blurhash != widget.blurhash ||
        oldWidget.width != widget.width ||
        oldWidget.height != widget.height) {
      _initBlurhash();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_data != null) {
      return Image.memory(
        _data!,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: true,
      );
    }
    return FutureBuilder<Uint8List?>(
      future: _future,
      initialData: _data,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) {
          return Container(
            width: widget.width,
            height: widget.height,
            color: Theme.of(context).colorScheme.onInverseSurface,
          );
        }
        return Image.memory(
          data,
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
          gaplessPlayback: true,
        );
      },
    );
  }
}

class BlurhashData {
  final String hsh;
  final int w;
  final int h;

  const BlurhashData({required this.hsh, required this.w, required this.h});

  factory BlurhashData.fromJson(Map<String, dynamic> json) =>
      BlurhashData(hsh: json['hsh'], w: json['w'], h: json['h']);

  Map<String, dynamic> toJson() => {'hsh': hsh, 'w': w, 'h': h};
}
