import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Pulsly/utils/shared_file_materializer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.danield.plusly.app/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('content-URI wordt via het native kanaal naar cache gekopieerd', () async {
    MethodCall? ontvangen;
    messenger.setMockMethodCallHandler(channel, (call) async {
      ontvangen = call;
      return '/data/user/0/app/cache/share_123_video.mp4';
    });

    final pad = await SharedFileMaterializer.materialize(
      'content://media/external/video/media/42',
    );

    expect(pad, '/data/user/0/app/cache/share_123_video.mp4');
    expect(ontvangen?.method, 'materialize');
    expect(
      ontvangen?.arguments,
      {'uri': 'content://media/external/video/media/42'},
    );
  });

  test("file-URI's worden ook via native gematerialiseerd", () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.arguments, {'uri': 'file:///storage/video.mp4'});
      return '/cache/video.mp4';
    });

    expect(
      await SharedFileMaterializer.materialize('file:///storage/video.mp4'),
      '/cache/video.mp4',
    );
  });

  test('gewoon bestandspad blijft ongewijzigd en raakt het kanaal niet', () async {
    var aangeroepen = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      aangeroepen = true;
      return null;
    });

    expect(
      await SharedFileMaterializer.materialize('/storage/emulated/0/video.mp4'),
      '/storage/emulated/0/video.mp4',
    );
    expect(aangeroepen, isFalse);
  });

  test('zonder native kanaal valt het terug op het gestripte pad', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw MissingPluginException('geen kanaal');
    });

    expect(
      await SharedFileMaterializer.materialize('file:///storage/video.mp4'),
      '/storage/video.mp4',
    );
  });
}
