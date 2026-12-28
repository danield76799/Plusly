import 'dart:io';

import 'package:path/path.dart' as path;

/// Maakt van een onbetrouwbare bestandsnaam een veilige basename.
///
/// Bestandsnamen uit Matrix-events zijn door de afzender te bepalen. Zonder
/// deze grens kan een naam als `../../Android/data/...` bij een download of
/// tijdelijke media-cache buiten de doelmap terechtkomen.
String sanitizeFileName(String input, {String fallback = 'download'}) {
  var name = input.trim();
  if (name.isEmpty) return fallback;

  // Behandel zowel Unix- als Windows-scheidingstekens als scheidingsteken en
  // houd alleen het laatste padsegment over.
  name = name.replaceAll('\\', '/');
  final segments = name.split('/').where((segment) => segment.isNotEmpty);
  name = segments.isEmpty ? fallback : segments.last;

  // Tekens die op een van de ondersteunde platformen een pad of stream kunnen
  // beïnvloeden, plus de speciale `.`/`..`-segmenten.
  name = name.replaceAll(RegExp(r'[\x00-\x1f<>:"/\\|?*]'), '_');
  name = name.replaceAll(RegExp(r'^\.+'), '');
  name = name.replaceAll('..', '_');

  if (name.isEmpty) return fallback;

  // Bewaar de extensie bij extreem lange namen; bestandssystemen hebben
  // doorgaans een limiet van 255 bytes per segment.
  if (name.length > 180) {
    final extension = path.extension(name);
    final stem = name.substring(0, 180 - extension.length);
    name = '$stem$extension';
  }
  return name;
}

/// Geeft een bestand binnen [directory] terug en controleert dat het
/// canonieke pad niet buiten die map liegt.
File safeFileInDirectory(
  Directory directory,
  String input, {
  String fallback = 'download',
}) {
  final root = path.canonicalize(directory.absolute.path);
  final file = File(path.join(root, sanitizeFileName(input, fallback: fallback)));
  final canonical = path.canonicalize(file.path);
  if (!path.isWithin(root, canonical)) {
    throw ArgumentError.value(input, 'input', 'Bestandsnaam valt buiten de doelmap');
  }
  return file;
}
