import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/utils/client_download_content_extension.dart';
import 'package:Pulsly/utils/app_logger.dart';
import 'package:Pulsly/widgets/matrix.dart';

class MxcImage extends StatefulWidget {
  final Uri? uri;
  final Event? event;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final bool isThumbnail;
  final bool animated;
  final Duration retryDuration;
  final Duration animationDuration;
  final Curve animationCurve;
  final ThumbnailMethod thumbnailMethod;

  /// Shown while the image is loading.
  final Widget Function(BuildContext context)? placeholder;

  /// Shown when the image could not be loaded after all retries. Defaults to
  /// a broken-image icon with tap-to-retry. Never falls back to [placeholder]:
  /// a loading spinner must not be shown forever on failure.
  final Widget Function(BuildContext context)? errorPlaceholder;

  final String? cacheKey;
  final Client? client;
  final BorderRadius borderRadius;

  const MxcImage({
    this.uri,
    this.event,
    this.width,
    this.height,
    this.fit,
    this.placeholder,
    this.errorPlaceholder,
    this.isThumbnail = true,
    this.animated = false,
    this.animationDuration = const Duration(milliseconds: 200),
    this.retryDuration = const Duration(seconds: 2),
    this.animationCurve = Curves.easeInOut,
    this.thumbnailMethod = ThumbnailMethod.scale,
    this.cacheKey,
    this.client,
    this.borderRadius = BorderRadius.zero,
    super.key,
  });

  /// Byte-bounded LRU cache shared across all MxcImage instances.
  /// Caps both entry count and total compressed bytes (32 MB) so scrolling
  /// through photo-heavy chats cannot exhaust mobile RAM.
  static final _imageDataCache = _ByteLruCache<String>(
    maxEntries: 250,
    maxBytes: 32 * 1024 * 1024,
    maxEntryBytes: 8 * 1024 * 1024,
  );

  /// Clears the in-memory image byte cache (e.g. on OS memory pressure).
  static void clearCache() => _imageDataCache.clear();

  /// Preload a single image into the shared cache.
  static Future<void> preload(Event event, {required double thumbnailSize}) async {
    final cacheKey = '${event.eventId}_thumb_${thumbnailSize.toInt()}';
    if (_imageDataCache.containsKey(cacheKey)) return;

    try {
      final data = await event.downloadAndDecryptAttachment(
        getThumbnail: true,
      );
      if (data.bytes.isNotEmpty) {
        _imageDataCache.put(cacheKey, data.bytes);
      }
    } catch (e, s) {
      AppLogger.debug('Afbeelding voorladen mislukt', e, s);
    }
  }

  /// Preload multiple images into the shared cache.
  static Future<void> preloadAll(
    Iterable<Event> events, {
    required double thumbnailSize,
  }) async {
    await Future.wait(events.map((e) => preload(e, thumbnailSize: thumbnailSize)));
  }

  @override
  State<MxcImage> createState() => _MxcImageState();
}

class _MxcImageState extends State<MxcImage> {
  Uint8List? _currentData;
  bool _isLoading = false;
  int _retryCount = 0;

  /// Sequence number of the current load attempt. Completion handlers of
  /// outdated attempts (the widget now shows another resource) are ignored.
  int _requestSeq = 0;

  /// Stable identity of the displayed resource. Never based on object
  /// identity: the timeline creates fresh [Event] instances for the same
  /// event on every rebuild. Comparing instances would restart the download
  /// on every sync, so large photos would never finish loading.
  late String _identity;

  static const int _maxRetries = 3;

  /// Hard upper bound for one load attempt. Without it a hanging homeserver
  /// keeps the placeholder spinning forever.
  static const Duration _loadTimeout = Duration(seconds: 15);

  static String _identityOf(MxcImage w) {
    final id = w.cacheKey ?? w.event?.eventId ?? w.uri?.toString() ?? '';
    return '$id|thumb=${w.isThumbnail}|anim=${w.animated}';
  }

  String? get _effectiveCacheKey {
    if (widget.cacheKey != null) return widget.cacheKey;
    if (widget.event != null) {
      final suffix = widget.isThumbnail ? '_thumb' : '';
      return '${widget.event!.eventId}$suffix';
    }
    if (widget.uri != null) {
      final suffix = widget.isThumbnail ? '_thumb' : '';
      return '${widget.uri}$suffix';
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _identity = _identityOf(widget);
    _currentData = _getFromCache();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureLoaded();
  }

  @override
  void didUpdateWidget(MxcImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newIdentity = _identityOf(widget);
    if (newIdentity == _identity) return; // rebuild of the same resource
    _identity = newIdentity;
    _requestSeq++; // invalidate the in-flight attempt
    setState(() {
      _retryCount = 0;
      _isLoading = false;
      _currentData = _getFromCache();
    });
    _ensureLoaded();
  }

  Uint8List? _getFromCache() {
    final key = _effectiveCacheKey;
    if (key != null) {
      return MxcImage._imageDataCache.get(key);
    }
    return null;
  }

  void _saveToCache(Uint8List data) {
    final key = _effectiveCacheKey;
    if (key != null) {
      MxcImage._imageDataCache.put(key, data);
    }
  }

  void _ensureLoaded() {
    if (widget.uri == null && widget.event == null) return;
    if (_currentData != null && _currentData!.isNotEmpty) return;
    if (_isLoading || _retryCount >= _maxRetries) return;
    _startLoad();
  }

  void _startLoad() {
    final seq = ++_requestSeq;
    setState(() => _isLoading = true);
    _runLoad(seq);
  }

  Future<void> _runLoad(int seq) async {
    Uint8List? bytes;
    try {
      final client =
          widget.client ?? widget.event?.room.client ?? Matrix.of(context).client;
      bytes = await _performLoad(client).timeout(_loadTimeout);
    } catch (e, s) {
      // Every thrown object must lead to a retry. The matrix SDK throws plain
      // strings for common failures ('Bad status code', missing thumbnail, …)
      // and those are neither [Exception] nor [Error]. If they skip the retry
      // the widget keeps the loading placeholder forever.
      Logs().d('Error loading mxc image', e, s);
      bytes = null;
    }

    if (!mounted || seq != _requestSeq) return;

    if (bytes != null && bytes.isNotEmpty) {
      _saveToCache(bytes);
      setState(() {
        _currentData = bytes;
        _isLoading = false;
        _retryCount = 0;
      });
      return;
    }

    setState(() {
      _isLoading = false;
      _retryCount++;
    });
    if (_retryCount >= _maxRetries) {
      // build() now renders the error state.
      Logs().w('MxcImage failed to load after $_maxRetries attempts: $_identity');
      return;
    }

    // Exponential backoff: 2s, 4s, 8s…
    final delay = widget.retryDuration * pow(2, _retryCount - 1);
    Future.delayed(delay, () {
      if (!mounted || seq != _requestSeq) return;
      _ensureLoaded();
    });
  }

  Future<Uint8List?> _performLoad(Client client) async {
    final uri = widget.uri;
    final event = widget.event;

    if (uri != null) {
      final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
      final realWidth = widget.width != null
          ? widget.width! * devicePixelRatio
          : null;
      final realHeight = widget.height != null
          ? widget.height! * devicePixelRatio
          : null;

      if (widget.isThumbnail) {
        try {
          final thumb = await client.downloadMxcCached(
            uri,
            width: realWidth,
            height: realHeight,
            thumbnailMethod: widget.thumbnailMethod,
            isThumbnail: true,
            animated: widget.animated,
          );
          if (thumb.isNotEmpty) return thumb;
        } on MxcDownloadHttpException catch (e) {
          if (e.statusCode == 404) rethrow;
          Logs().d('Thumbnail download failed for $uri, falling back to full', e);
        } catch (e) {
          Logs().d('Thumbnail download failed for $uri, falling back to full', e);
        }
        return await client.downloadMxcCached(
          uri,
          isThumbnail: false,
          animated: widget.animated,
        );
      }

      return await client.downloadMxcCached(
        uri,
        width: realWidth,
        height: realHeight,
        thumbnailMethod: widget.thumbnailMethod,
        isThumbnail: false,
        animated: widget.animated,
      );
    }

    if (event == null) return null;

    final useThumbnail = widget.isThumbnail && event.hasThumbnail;
    if (!useThumbnail &&
        !{
          MessageTypes.Image,
          MessageTypes.Sticker,
        }.contains(event.messageType)) {
      throw Exception(
        'Event of type ${event.messageType} has no thumbnail!',
      );
    }

    MatrixFile data;
    if (useThumbnail) {
      try {
        data = await event.downloadAndDecryptAttachment(getThumbnail: true);
      } catch (e) {
        // The advertised thumbnail is regularly missing on the server
        // (bridges, expired media). Fall back to the full attachment instead
        // of failing; the bytes are rescaled by the renderer anyway.
        Logs().w('Thumbnail failed for ${event.eventId}, using full image', e);
        data = await event.downloadAndDecryptAttachment(getThumbnail: false);
      }
    } else {
      data = await event.downloadAndDecryptAttachment(getThumbnail: false);
    }

    // Do NOT reject bytes based on the declared mimetype: bridges and some
    // clients label images as application/octet-stream, and the SDK then
    // hands back a file that is not a MatrixImageFile even though the bytes
    // are a perfectly fine image. The event type already guarantees this is
    // an image; Image.memory rejects truly invalid data via its errorBuilder.
    return data.bytes.isEmpty ? null : data.bytes;
  }

  void _retryFromScratch() {
    if (_isLoading) return;
    setState(() => _retryCount = 0);
    _ensureLoaded();
  }

  Widget _buildPlaceholder(BuildContext context) =>
      widget.placeholder?.call(context) ??
      SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(
          child: CircularProgressIndicator.adaptive(strokeWidth: 2),
        ),
      );

  Widget _buildError(BuildContext context) {
    if (widget.errorPlaceholder != null) {
      return widget.errorPlaceholder!(context);
    }
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: InkWell(
          onTap: _retryFromScratch,
          child: Center(
            child: Icon(
              Icons.broken_image_outlined,
              size: min(widget.height ?? 64, 64),
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  (int?, int?) _decodeDimensions(BuildContext context) {
    if (widget.animated) return (null, null);
    final w = widget.width;
    final h = widget.height;
    final hasW = w != null && w.isFinite && w > 0;
    final hasH = h != null && h.isFinite && h > 0;
    if (!hasW && !hasH) return (null, null);

    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (widget.fit == BoxFit.cover) {
      // Allow 2x headroom so non-square photos stay crisp when cropped by cover
      // while still avoiding full-resolution (e.g. 4000x3000) bitmap decodes.
      final maxSide = max(hasW ? w : 0.0, hasH ? h : 0.0);
      final target = (maxSide * dpr * 2).round().clamp(64, 1024);
      return (target, null);
    }
    if (hasW) {
      return ((w * dpr).round().clamp(1, 2048), null);
    }
    return (null, (h! * dpr).round().clamp(1, 2048));
  }

  @override
  Widget build(BuildContext context) {
    final data = _currentData;

    if (data == null || data.isEmpty) {
      if (_retryCount >= _maxRetries && !_isLoading) {
        return _buildError(context);
      }

      return KeyedSubtree(
        key: const ValueKey('placeholder'),
        child: _buildPlaceholder(context),
      );
    }

    // Use a Dart record (structural ==/hashCode) rather than a List (identity ==)
    // so rebuilds reuse the existing RepaintBoundary and GPU texture instead of
    // unmounting and re-decoding the image on every parent rebuild.
    final repaintKey = ValueKey((
      _effectiveCacheKey ?? widget.uri,
      widget.width,
      widget.height,
      widget.isThumbnail,
      widget.fit,
    ));

    final (cacheWidth, cacheHeight) = _decodeDimensions(context);

    final imageWidget = Image.memory(
      data,
      width: widget.width,
      height: widget.height,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      fit: widget.fit,
      gaplessPlayback: true,
      filterQuality: widget.isThumbnail
          ? (widget.width ?? 0) < 100
              ? FilterQuality.none // Scherpe pixels bij kleine thumbnails
              : FilterQuality.low
          : FilterQuality.medium,
      errorBuilder: (context, e, s) {
        Logs().d('Unable to render mxc image', e, s);
        return _buildError(context);
      },
    );

    final child = widget.borderRadius == BorderRadius.zero
        ? imageWidget
        : ClipRRect(borderRadius: widget.borderRadius, child: imageWidget);

    return RepaintBoundary(key: repaintKey, child: child);
  }
}

/// Byte- and entry-bounded LRU cache for encoded image bytes.
class _ByteLruCache<K> {
  final int maxEntries;
  final int maxBytes;
  final int maxEntryBytes;
  final _map = <K, Uint8List>{};
  int _totalBytes = 0;

  _ByteLruCache({
    required this.maxEntries,
    required this.maxBytes,
    required this.maxEntryBytes,
  });

  Uint8List? get(K key) {
    final value = _map.remove(key);
    if (value != null) {
      _map[key] = value;
    }
    return value;
  }

  bool containsKey(K key) => _map.containsKey(key);

  void put(K key, Uint8List value) {
    final size = value.lengthInBytes;
    if (size > maxEntryBytes) return;

    final previous = _map.remove(key);
    if (previous != null) {
      _totalBytes -= previous.lengthInBytes;
    }
    _map[key] = value;
    _totalBytes += size;

    while (_map.length > maxEntries || _totalBytes > maxBytes) {
      if (_map.isEmpty) break;
      final oldestKey = _map.keys.first;
      final removed = _map.remove(oldestKey);
      if (removed != null) {
        _totalBytes -= removed.lengthInBytes;
      }
    }
  }

  void clear() {
    _map.clear();
    _totalBytes = 0;
  }
}
