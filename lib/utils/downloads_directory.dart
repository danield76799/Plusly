import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:Pulsly/utils/platform_infos.dart';

/// Geeft een schrijfbare downloadmap terug.
///
/// Op Android is `/sdcard/Download` sinds scoped storage niet rechtstreeks
/// schrijfbaar vanuit de app. Gebruik daarom de door het systeem aangewezen
/// externe app-map; op desktop blijft de normale Downloads-map gebruikt
/// worden.
Future<String> getDownloadsDirectory() async {
  if (PlatformInfos.isAndroid) {
    final external = await getExternalStorageDirectory();
    if (external != null) return '${external.path}/Plusly';
    final documents = await getApplicationDocumentsDirectory();
    return '${documents.path}/Plusly';
  }
  if (PlatformInfos.isLinux) {
    return "${Platform.environment['HOME']}/Downloads/Plusly";
  }
  if (PlatformInfos.isWindows) {
    return "${Platform.environment['USERPROFILE']}\\Downloads\\Plusly";
  }
  return '';
}
