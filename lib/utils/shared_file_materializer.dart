import 'package:flutter/services.dart';

/// Zet een gedeelde URI om naar een lokaal leesbaar bestandspad.
///
/// Op Android kunnen share-intents een `content://`-URI leveren. `XFile`
/// probeert zo'n pad met `dart:io` te openen en dat mislukt; daardoor verdween
/// een gedeelde video stil. De native `ShareFileChannel` kopieert de stream
/// naar de app-cache en geeft het cache-pad terug.
class SharedFileMaterializer {
  static const MethodChannel _channel = MethodChannel(
    'com.danield.plusly.app/share',
  );

  static Future<String> materialize(String path) async {
    if (!path.startsWith('content://') && !path.startsWith('file://')) {
      return path;
    }
    try {
      final result = await _channel.invokeMethod<String>('materialize', {
        'uri': path,
      });
      if (result != null && result.isNotEmpty) return result;
    } on MissingPluginException {
      // Platforms zonder native kanaal (desktop/tests) gebruiken het pad.
    } on PlatformException {
      // Laat de caller het originele pad proberen; die kan een leesfout tonen.
    }
    return path.replaceFirst('file://', '');
  }
}
