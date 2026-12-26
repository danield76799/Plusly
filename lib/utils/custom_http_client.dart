import 'dart:convert';
import 'dart:io';

import 'package:cronet_http/cronet_http.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/isrg_x1.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/utils/platform_infos.dart';

class CustomHttpClient {
  static HttpClient? customHttpClient(String? cert) {
    if (PlatformInfos.isWeb) return null;

    final context = SecurityContext.defaultContext;

    if (PlatformInfos.isAndroid) {
      try {
        if (cert != null) {
          final bytes = utf8.encode(cert);
          context.setTrustedCertificatesBytes(bytes);
        }
      } on TlsException catch (e) {
        if (e.osError != null &&
            e.osError!.message.contains('CERT_ALREADY_IN_HASH_TABLE')) {
        } else {
          rethrow;
        }
      }
    }

    final client = HttpClient(context: context);

    if (AppSettings.httpProxy.value.isNotEmpty) {
      client.findProxy = (uri) {
        return "PROXY ${AppSettings.httpProxy.value};";
      };
    }

    return client;
  }

  static http.Client createHTTPClient() {
    if (PlatformInfos.isAndroid && AppSettings.httpProxy.value.isEmpty) {
      try {
        return CronetClient.fromCronetEngine(
          CronetEngine.build(
            enableQuic: true,
            enableHttp2: true,
          ),
          closeEngine: true,
        );
      } catch (e) {
        Logs().d(
          'No Cronet provider available, falling back to IOClient: $e',
        );
      }
    }
    return IOClient(customHttpClient(ISRG_X1));
  }
}
