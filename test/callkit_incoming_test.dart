// Regressietests voor het native inkomende-callscherm (CallKit).
//
// Doel: een inkomend 1:1-gesprek terwijl de app op de achtergrond staat,
// moet via CallKit een echt beltscherm tonen en van daaruit aangenomen of
// afgewezen kunnen worden. Zonder deze koppeling bleef de app afhankelijk van
// de Flutter-overlay die alleen werkt als de app al op de voorgrond staat.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _bron(String pad) => File(pad).readAsStringSync();

void main() {
  late String voip;
  late String pubspec;

  setUpAll(() {
    voip = _bron('lib/utils/voip_plugin.dart');
    pubspec = _bron('pubspec.yaml');
  });

  test('flutter_callkit_incoming is een echte dependency', () {
    expect(pubspec, contains('flutter_callkit_incoming:'));
  });

  test('CallKit toont een inkomend gesprek voor de achtergrondroute', () {
    expect(voip, contains('_showCallKitIncoming'));
    expect(voip, contains('FlutterCallkitIncoming.showCallkitIncoming'));
    expect(voip, contains('FlutterCallkitIncoming.activeCalls'));
    expect(voip, contains("call.direction == CallDirection.kIncoming"));
    expect(voip, contains('!wasForeground'));
  });

  test('CallKit-events accepteren, weigeren en time-outen het gesprek', () {
    expect(voip, contains('FlutterCallkitIncoming.onEvent.listen'));
    expect(voip, contains('CallEventActionCallAccept'));
    expect(voip, contains('CallEventActionCallDecline'));
    expect(voip, contains('CallEventActionCallTimeout'));
    expect(voip, contains('CallEventActionCallEnded'));
    expect(voip, contains('await call.answer()'));
    expect(voip, contains('call?.reject()'));
  });

  test('CallKit wordt opgeruimd als het gesprek eindigt', () {
    expect(voip, contains('_callKitSessions.remove(session.callId)'));
    expect(voip, contains('FlutterCallkitIncoming.endCall(session.callId)'));
  });

  test('Play-build laat CallKit weg tot de Play Console-verklaring geregeld is', () {
    expect(voip, contains("bool.fromEnvironment(\n    'PLUSLY_PLAYSTORE'"));
    expect(voip, contains('!_isPlayStoreBuild'));

    final playManifest = _bron(
      'android/app/src/playstore/AndroidManifest.xml',
    );
    expect(
      playManifest,
      contains('android.permission.FOREGROUND_SERVICE_PHONE_CALL'),
    );
    expect(
      playManifest,
      contains('com.hiennv.flutter_callkit_incoming.CallkitNotificationService'),
    );
    expect(playManifest, contains('tools:node="remove"'));
  });
}
