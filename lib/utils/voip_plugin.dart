import 'dart:core';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as webrtc_impl;
import 'package:matrix/matrix.dart';
import 'package:webrtc_interface/webrtc_interface.dart' hide Navigator;

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat_list/chat_list.dart';
import 'package:Pulsly/pages/dialer/dialer.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import '../widgets/matrix.dart';

class VoipPlugin with WidgetsBindingObserver implements WebRTCDelegate {
  final MatrixState matrix;
  Client get client => matrix.client;
  VoipPlugin(this.matrix) {
    voip = VoIP(client, this);
    if (!kIsWeb) {
      final wb = WidgetsBinding.instance;
      wb.addObserver(this);
      didChangeAppLifecycleState(wb.lifecycleState);
      if (PlatformInfos.isMobile && !_isPlayStoreBuild) {
        FlutterCallkitIncoming.onEvent.listen(_handleCallKitEvent);
      }
    }
  }

  // De Play-build heeft CallKit (nog) niet in het manifest: de Play Console
  // eist daarvoor een aparte foreground-serviceverklaring. De GitHub-build
  // gebruikt CallKit wel; de Play-build valt terug op de Flutter-calloverlay.
  static const bool _isPlayStoreBuild = bool.fromEnvironment(
    'PLUSLY_PLAYSTORE',
  );
  bool background = false;
  bool speakerOn = false;
  bool overlayMinimised = false;
  late VoIP voip;
  OverlayEntry? overlayEntry;
  final Map<String, CallSession> _callKitSessions = {};
  BuildContext get context => matrix.context;

  final ValueNotifier<CallSession?> currentCallNotifier = ValueNotifier(null);
  CallSession? get currentCallSession => currentCallNotifier.value;
  set currentCallSession(CallSession? value) =>
      currentCallNotifier.value = value;

  @override
  void didChangeAppLifecycleState(AppLifecycleState? state) {
    background =
        (state == AppLifecycleState.detached ||
        state == AppLifecycleState.paused);
  }

  void addCallingOverlay(String callId, CallSession call) {
    final context = ChatList.contextForVoip;
    if (context == null) {
      Logs().e('[VOIP] addCallingOverlay: No context available — ChatList.contextForVoip not set');
      return;
    }

    if (overlayEntry != null) {
      Logs().e('[VOIP] addCallingOverlay: The call session already exists?');
      overlayEntry!.remove();
    }

    overlayMinimised = false;

    overlayEntry = OverlayEntry(
      builder: (_) => Calling(
        context: context,
        client: client,
        callId: callId,
        call: call,
        startedAt: DateTime.now(),
        onClear: () {
          overlayEntry?.remove();
          overlayEntry = null;
        },
      ),
      canSizeOverlay: true,
    );
    Overlay.of(context).insert(overlayEntry!);
  }

  @override
  MediaDevices get mediaDevices => webrtc_impl.navigator.mediaDevices;

  @override
  bool get isWeb => kIsWeb;

  @override
  Future<RTCPeerConnection> createPeerConnection(
    Map<String, dynamic> configuration, [
    Map<String, dynamic> constraints = const {},
  ]) => webrtc_impl.createPeerConnection(configuration, constraints);

  Future<bool> get hasCallingAccount async => false;

  @override
  Future<void> playRingtone() async {
    try {
      if (AppSettings.ringtone.value == 'system') {
        FlutterRingtonePlayer().playRingtone(looping: true);
      } else if (kIsWeb ||
          PlatformInfos.isMobile ||
          PlatformInfos.isMacOS ||
          PlatformInfos.isLinux) {
        final player = callSoundPlayer = AudioPlayer(playerId: 'ringtone');
        player.setReleaseMode(ReleaseMode.loop);
        player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              audioMode: AndroidAudioMode.ringtone,
              usageType: AndroidUsageType.notificationRingtone,
            ),
          ),
        );
        player.play(
          AssetSource(AppConfig.ringtoneFiles[AppSettings.ringtone.value]!),
        );
      }
    } catch (ex) {
      Logs().e("Failed to play ringtone", ex);
    }
  }

  @override
  Future<void> stopRingtone() async {
    try {
      Logs().w("Stopping ringtone");
      if (AppSettings.ringtone.value == 'system') {
        FlutterRingtonePlayer().stop();
      } else {
        await callSoundPlayer?.stop();
        await callSoundPlayer?.release();
        await callSoundPlayer?.dispose();
        callSoundPlayer = null;
      }
    } catch (ex) {
      Logs().e("Failed to stop ringtone", ex);
    }
  }

  AudioPlayer? callSoundPlayer;

  Future<void> playCallingSound(CallSession call) async {
    if (callSoundPlayer != null) return;
    if (call.direction == CallDirection.kOutgoing) {
      if (!{
        CallState.kInviteSent,
        CallState.kConnecting,
        CallState.kRinging,
      }.contains(call.state)) {
        return;
      }
      Logs().w("Playing kOutgoing call sound");
      final path = 'sounds/${call.state.name}.ogg';
      if (kIsWeb ||
          PlatformInfos.isMobile ||
          PlatformInfos.isMacOS ||
          PlatformInfos.isLinux) {
        final player = callSoundPlayer = AudioPlayer(playerId: 'ringtone');
        player.setReleaseMode(ReleaseMode.loop);
        player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              audioMode: AndroidAudioMode.inCall,
              usageType: AndroidUsageType.voiceCommunication,
            ),
          ),
        );
        player.play(AssetSource(path));
      } else {
        Logs().w('Playing sound not implemented for this platform!');
      }
    } else if (call.state == CallState.kRinging) {
      Logs().w("Playing ringtone, ${call.direction.name}");
      playRingtone();
    }
  }

  AudioPlayer? sfxPlayer;

  Future<void> playSoundEffect(String name) async {
    try {
      Logs().w("Playing $name call sfx");
      final path = 'sounds/$name.ogg';
      if (kIsWeb ||
          PlatformInfos.isMobile ||
          PlatformInfos.isMacOS ||
          PlatformInfos.isLinux) {
        final player = sfxPlayer = AudioPlayer(playerId: 'sfx');
        player.setReleaseMode(ReleaseMode.release);
        player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              audioMode: AndroidAudioMode.inCall,
              usageType: AndroidUsageType.voiceCommunication,
            ),
          ),
        );
        player.play(AssetSource(path));
      } else {
        Logs().w('Playing sound not implemented for this platform!');
      }
    } catch (e) {
      Logs().e("Failed to play sound effect", e);
    }
  }

  Future<void> stopCallingSound() async {
    if (callSoundPlayer != null) {
      await callSoundPlayer?.stop();
      await callSoundPlayer?.dispose();
      callSoundPlayer = null;
    }
    if (sfxPlayer != null) {
      await sfxPlayer?.stop();
      await sfxPlayer?.dispose();
      sfxPlayer = null;
    }
    stopRingtone();
  }

  CallKitParams _callKitParams(CallSession call) {
    final l10n = L10n.of(context);
    final isVideo = call.type == CallType.kVideo;
    final room = call.room;
    final avatar = room.avatar?.toString();
    return CallKitParams(
      id: call.callId,
      extra: {'callId': call.callId},
      appName: AppConfig.applicationName,
      nameCaller: room.getLocalizedDisplayname(MatrixLocals(l10n)),
      avatar: avatar,
      handle: isVideo ? l10n.videoCall : l10n.voiceCall,
      type: isVideo ? 1 : 0,
      duration: 45000,
      headers: avatar == null
          ? null
          : {'authorization': 'Bearer ${client.accessToken}'},
      missedCallNotification: NotificationParams(
        showNotification: true,
        isShowCallback: true,
        subtitle: l10n.callEnded,
        callbackText: l10n.callAction,
      ),
      android: AndroidParams(
        textAccept: l10n.accept,
        textDecline: l10n.decline,
        ringtonePath: 'system_ringtone_default',
        incomingCallNotificationChannelName: l10n.incomingCall,
        missedCallNotificationChannelName: l10n.callEnded,
        isShowFullLockedScreen: AppSettings.incomingCallsOnLockScreen.value,
      ),
      ios: IOSParams(
        iconName: 'LaunchImage',
        handleType: 'generic',
        supportsVideo: isVideo,
        maximumCallGroups: 1,
        maximumCallsPerCallGroup: 1,
        supportsDTMF: false,
        supportsHolding: false,
        supportsGrouping: false,
        supportsUngrouping: false,
        includesCallsInRecents: true,
        ringtonePath: 'system_ringtone_default',
        audioSessionMode: isVideo ? 'videoChat' : 'voiceChat',
        audioSessionActive: true,
        audioSessionPreferredSampleRate: 44100.0,
        audioSessionPreferredIOBufferDuration: 0.005,
      ),
    );
  }

  Future<void> _showCallKitIncoming(CallSession call) async {
    if (_isPlayStoreBuild) return;
    try {
      final active = await FlutterCallkitIncoming.activeCalls();
      if (active.any((c) => c.id == call.callId)) return;
      await FlutterCallkitIncoming.showCallkitIncoming(_callKitParams(call));
      Logs().w('[VOIP] CallKit incoming shown for ${call.callId}');
    } catch (e, s) {
      Logs().e('CallKit show incoming failed', e, s);
    }
  }

  Future<void> _handleCallKitEvent(CallEvent? event) async {
    if (_isPlayStoreBuild) return;
    switch (event) {
      case CallEventActionCallAccept():
        final call = _callKitSessions[event.callKitParams.id] ??
            (currentCallSession?.callId == event.callKitParams.id
                ? currentCallSession
                : null);
        if (call == null) {
          Logs().w(
            '[VOIP] CallKit accept without matching CallSession: '
            '${event.callKitParams.id}',
          );
          return;
        }
        Logs().w('[VOIP] CallKit accept ${call.callId}');
        try {
          if (PlatformInfos.isAndroid) {
            FlutterForegroundTask.wakeUpScreen();
            FlutterForegroundTask.launchApp();
          }
          await FlutterCallkitIncoming.setCallConnected(call.callId);
          await call.answer();
          currentCallSession = call;
          overlayMinimised = false;
          addCallingOverlay(call.callId, call);
        } catch (e, s) {
          Logs().e('CallKit accept failed', e, s);
        }
      case CallEventActionCallDecline():
        final call = _callKitSessions[event.callKitParams.id];
        Logs().w('[VOIP] CallKit decline ${event.callKitParams.id}');
        try {
          await call?.reject();
        } catch (e, s) {
          Logs().e('CallKit decline failed', e, s);
        }
        _callKitSessions.remove(event.callKitParams.id);
        await FlutterCallkitIncoming.endCall(event.callKitParams.id);
      case CallEventActionCallTimeout():
        final call = _callKitSessions[event.id];
        Logs().w('[VOIP] CallKit timeout ${event.id}');
        try {
          await call?.reject();
        } catch (e, s) {
          Logs().e('CallKit timeout reject failed', e, s);
        }
        _callKitSessions.remove(event.id);
        await FlutterCallkitIncoming.endCall(event.id);
      case CallEventActionCallEnded():
        final id = event.callKitParams.id;
        final call = _callKitSessions.remove(id);
        if (call != null && !call.callHasEnded) {
          try {
            await call.hangup(reason: CallErrorCode.userHangup);
          } catch (e, s) {
            Logs().e('CallKit hangup failed', e, s);
          }
        }
        await FlutterCallkitIncoming.endCall(id);
      default:
        break;
    }
  }

  @override
  Future<void> handleNewCall(CallSession call) async {
    if (call.direction == .kIncoming &&
        call.remoteUserId == call.client.userID) {
      Logs().w(
        "Ignoring a call from ourselves, it's probably a call to someone else from different device.",
      );
      return;
    }
    if (call.direction == .kOutgoing &&
        call.localParticipant?.deviceId != client.deviceID) {
      Logs().w("Ignoring an outgoing call with different device ID");
      return;
    }

    var wasForeground = !background;
    if (PlatformInfos.isAndroid) {
      try {
        wasForeground = await FlutterForegroundTask.isAppOnForeground;

        await matrix.store.setString(
          'wasForeground',
          wasForeground ? 'true' : 'false',
        );
        FlutterForegroundTask.setOnLockScreenVisibility(
          AppSettings.incomingCallsOnLockScreen.value,
        );
      } catch (e) {
        Logs().e('VOIP foreground check failed $e');
      }
    }

    // Inkomend gesprek terwijl de app niet op de voorgrond staat: laat het
    // systeem-CallKit-scherm zien in plaats van de app naar voren te trekken.
    // Zo krijgt de gebruiker ook op het vergrendelscherm een echt beltscherm.
    if (call.direction == CallDirection.kIncoming &&
        PlatformInfos.isMobile &&
        !_isPlayStoreBuild &&
        !wasForeground) {
      currentCallSession = call;
      overlayMinimised = false;
      _callKitSessions[call.callId] = call;
      await _showCallKitIncoming(call);
      return;
    }

    if (PlatformInfos.isAndroid) {
      try {
        FlutterForegroundTask.wakeUpScreen();
        FlutterForegroundTask.launchApp();
      } catch (e) {
        Logs().e('VOIP foreground failed $e');
      }
      // use fallback flutter call pages for outgoing and video calls.
      if (!call.callHasEnded) {
        currentCallSession = call;
        overlayMinimised = false;
      }
      Logs().w("current call session ${call.callId}");
      playCallingSound(call);
      addCallingOverlay(call.callId, call);
    } else {
      if (!call.callHasEnded) {
        currentCallSession = call;
        overlayMinimised = false;
      }
      addCallingOverlay(call.callId, call);
    }
  }

  @override
  Future<void> handleCallEnded(CallSession session) async {
    _callKitSessions.remove(session.callId);
    if (!kIsWeb && PlatformInfos.isMobile && !_isPlayStoreBuild) {
      try {
        await FlutterCallkitIncoming.endCall(session.callId);
      } catch (e, s) {
        Logs().e('CallKit endCall cleanup failed', e, s);
      }
    }
    if (session.callHasEnded && session.callId == currentCallSession?.callId) {
      currentCallSession = null;
    }
    stopCallingSound();
    Logs().w("ended call session ${session.callId}");
    if (overlayEntry != null) {
      overlayEntry!.remove();
      overlayEntry = null;
      if (PlatformInfos.isAndroid) {
        FlutterForegroundTask.setOnLockScreenVisibility(false);
        FlutterForegroundTask.stopService();
        final wasForeground = matrix.store.getString('wasForeground');
        wasForeground == 'false' ? FlutterForegroundTask.minimizeApp() : null;
      }
    }
  }

  @override
  Future<void> handleGroupCallEnded(GroupCallSession groupCall) async {
    // TODO: implement handleGroupCallEnded
  }

  @override
  Future<void> handleNewGroupCall(GroupCallSession groupCall) async {
    // TODO: implement handleNewGroupCall
  }

  @override
  // TODO: implement canHandleNewCall
  bool get canHandleNewCall =>
      voip.currentCID == null && voip.currentGroupCID == null;

  @override
  Future<void> handleMissedCall(CallSession session) async {
    // TODO: implement handleMissedCall
  }

  @override
  // TODO: implement keyProvider
  EncryptionKeyProvider? get keyProvider => null;

  @override
  Future<void> registerListeners(CallSession session) async {
    // TODO: implement registerListeners
    if (!session.callHasEnded) {
      currentCallSession = session;
      overlayMinimised = false;
    }
    Logs().w("call register listeners ${session.direction.name}");
    // throw UnimplementedError();
  }
}
