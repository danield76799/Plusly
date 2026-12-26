import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripComments(String source) {
  return source
      .replaceAll(RegExp(r'//.*'), '')
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
}

void main() {
  test('CustomHttpClient gebruikt CronetClient met QUIC/HTTP3 op Android en valt veilig terug', () {
    final source = _stripComments(
      File('lib/utils/custom_http_client.dart').readAsStringSync(),
    );
    expect(source, contains("package:cronet_http/cronet_http.dart"));
    expect(source, contains('CronetClient.fromCronetEngine'));
    expect(source, contains('enableQuic: true'));
    expect(source, contains('enableHttp2: true'));
    expect(source, contains('IOClient(customHttpClient(ISRG_X1))'));
  });
}
