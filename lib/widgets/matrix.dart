import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:desktop_notifications/desktop_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_html/html.dart' as html;

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/app_logger.dart';
import 'package:Pulsly/utils/chat_widget_service.dart';
import 'package:Pulsly/utils/client_manager.dart';
import 'package:Pulsly/utils/init_with_restore.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/push_event_log.dart';
import 'package:Pulsly/utils/redacted_body_cache.dart';
import 'package:Pulsly/utils/uia_request_manager.dart';
import 'package:Pulsly/utils/voip_plugin.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/plusly_app.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import '../config/app_config.dart';
import '../config/setting_keys.dart';
import '../pages/key_verification/key_verification_dialog.dart';
import '../utils/account_bundles.dart';
import '../utils/background_push.dart';
import '../utils/badge_fixer.dart';
import 'local_notifications_extension.dart';

// import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Matrix extends StatefulWidget {
  final Widget? child;

  final List<Client> clients;

  final Map<String, String>? queryParameters;

  final SharedPreferences store;

  const Matrix({
    this.child,
    required this.clients,
    required this.store,
    this.queryParameters,
    super.key,
  });

  @override
  MatrixState createState() => MatrixState();

  /// Returns the (nearest) Client instance of your application.
  static MatrixState of(BuildContext context) =>
      Provider.of<MatrixState>(context, listen: false);
}

class MatrixState extends State<Matrix> with WidgetsBindingObserver {
  int _activeClient = -1;
  String? activeBundle;

  SharedPreferences get store => widget.store;

  XFile? loginAvatar;
  String? loginUsername;
  bool? loginRegistrationSupported;

  BackgroundPush? backgroundPush;

  Client get client {
    if (_activeClient >= 0 && _activeClient < widget.clients.length) {
      return widget.clients[_activeClient];
    }
    if (widget.clients.length == 1) {
      return widget.clients.first;
    }
    return currentBundle!.first!;
  }

  VoipPlugin? voipPlugin;

  bool get isMultiAccount => widget.clients.length > 1;

  int getClientIndexByMatrixId(String matrixId) =>
      widget.clients.indexWhere((client) => client.userID == matrixId);

  late String currentClientSecret;
  RequestTokenResponse? currentThreepidCreds;

  void setActiveClient(Client? cl) {
    final i = widget.clients.indexWhere((c) => c == cl);
    if (i != -1) {
      _activeClient = i;
      // TODO: Multi-client VoiP support
      createVoipPlugin();
    } else {
      Logs().w('Tried to set an unknown client ${cl!.userID} as active');
    }
  }

  List<Client?>? get currentBundle {
    if (!hasComplexBundles) {
      return List.from(widget.clients);
    }
    final bundles = accountBundles;
    if (bundles.containsKey(activeBundle)) {
      return bundles[activeBundle];
    }
    return bundles.values.first;
  }

  Map<String?, List<Client?>> get accountBundles {
    final resBundles = <String?, List<_AccountBundleWithClient>>{};
    for (var i = 0; i < widget.clients.length; i++) {
      final bundles = widget.clients[i].accountBundles;
      for (final bundle in bundles) {
        if (bundle.name == null) {
          continue;
        }
        resBundles[bundle.name] ??= [];
        resBundles[bundle.name]!.add(
          _AccountBundleWithClient(client: widget.clients[i], bundle: bundle),
        );
      }
    }
    for (final b in resBundles.values) {
      b.sort(
        (a, b) => a.bundle!.priority == null
            ? 1
            : b.bundle!.priority == null
            ? -1
            : a.bundle!.priority!.compareTo(b.bundle!.priority!),
      );
    }
    return resBundles.map(
      (k, v) => MapEntry(k, v.map((vv) => vv.client).toList()),
    );
  }

  bool get hasComplexBundles => accountBundles.values.any((v) => v.length > 1);

  Client? _loginClientCandidate;

  Future<Client> getLoginClient() async {
    if (widget.clients.isNotEmpty && !client.isLogged()) {
      return client;
    }
    final candidate = _loginClientCandidate ??=
        await ClientManager.createClient(
            '${AppConfig.applicationName}-${DateTime.now().millisecondsSinceEpoch}',
            store,
          )
          ..onLoginStateChanged.stream
              .where((l) => l == LoginState.loggedIn)
              .first
              .then((_) {
                if (!widget.clients.contains(_loginClientCandidate)) {
                  widget.clients.add(_loginClientCandidate!);
                }
                ClientManager.addClientNameToStore(
                  _loginClientCandidate!.clientName,
                  store,
                );
                _registerSubs(_loginClientCandidate!.clientName);
                _loginClientCandidate = null;
                PluslyApp.router.go('/rooms');
              });
    if (widget.clients.isEmpty) widget.clients.add(candidate);
    return candidate;
  }

  Client? getClientByName(String name) =>
      widget.clients.firstWhereOrNull((c) => c.clientName == name);

  final onRoomKeyRequestSub = <String, StreamSubscription>{};
  final onKeyVerificationRequestSub = <String, StreamSubscription>{};
  final onNotification = <String, StreamSubscription>{};
  final onLoginStateChanged = <String, StreamSubscription<LoginState>>{};
  final onUiaRequest = <String, StreamSubscription<UiaRequest>>{};

  String? _cachedPassword;
  Timer? _cachedPasswordClearTimer;

  String? get cachedPassword => _cachedPassword;

  set cachedPassword(String? p) {
    Logs().d('Password cached');
    _cachedPasswordClearTimer?.cancel();
    _cachedPassword = p;
    _cachedPasswordClearTimer = Timer(const Duration(minutes: 10), () {
      _cachedPassword = null;
      Logs().d('Cached Password cleared');
    });
  }

  bool webHasFocus = true;

  String? get activeRoomId {
    final route = PluslyApp.router.routeInformationProvider.value.uri.path;
    if (!route.startsWith('/rooms/')) return null;
    return route.split('/')[2];
  }

  final linuxNotifications = PlatformInfos.isLinux
      ? NotificationsClient()
      : null;
  final Map<String, int> linuxNotificationIds = {};

  final List<StreamSubscription<Event>> _bodyCacheSubs = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initMatrix();
    _startBodyCacheSubscriptions();
  }

  /// Bewaart de tekst van elk binnenkomend bericht in de
  /// [RedactedBodyCache].
  ///
  /// Waarom hier en niet alleen bij het tekenen van de bubbel: een bericht
  /// kan verwijderd worden terwijl je niet in die kamer bent, of terwijl de
  /// app uitgeschakeld stond. De Matrix-server bewaart de originele tekst
  /// dan niet meer. Door bij *binnenkomst* te cachen, is de tekst er
  /// alsnog als de app op dat moment draaide.
  ///
  /// `onTimelineEvent` vuurt voor alle kamers van de account, niet alleen
  /// voor de geopende kamer.
  void _startBodyCacheSubscriptions() {
    for (final c in widget.clients) {
      _bodyCacheSubs.add(
        c.onTimelineEvent.stream.listen(_cacheIncomingBody),
      );
    }
  }

  void _cacheIncomingBody(Event event) {
    try {
      if (event.redacted) return;
      if (event.type != EventTypes.Message) return;
      final body = event.text;
      if (body.isEmpty) return;
      RedactedBodyCache.instance.store(
        redactedCacheKey(event.room.id, event.eventId),
        body,
      );
    } catch (e) {
      // Caching is een extraatje; een fout mag nergens op storen.
      Logs().w('Body cache failed', e);
    }
  }

  Future<void> initConfig() async {
    try {
      final configJsonString = utf8.decode(
        (await http.get(Uri.parse('config.json'))).bodyBytes,
      );
      final configJson = json.decode(configJsonString);
      AppConfig.loadFromJson(configJson);
    } on FormatException catch (_) {
      Logs().v('[ConfigLoader] config.json not found');
    } catch (e) {
      Logs().v('[ConfigLoader] config.json not found', e);
    }
  }

  void _registerSubs(String name) {
    final c = getClientByName(name);
    if (c == null) {
      Logs().w(
        'Attempted to register subscriptions for non-existing client $name',
      );
      return;
    }
    onRoomKeyRequestSub[name] ??= c.onRoomKeyRequest.stream.listen((
      RoomKeyRequest request,
    ) async {
      if (widget.clients.any(
        ((cl) =>
            cl.userID == request.requestingDevice.userId &&
            cl.identityKey == request.requestingDevice.curve25519Key),
      )) {
        Logs().i(
          '[Key Request] Request is from one of our own clients, forwarding the key...',
        );
        await request.forwardKey();
      }
    });
    onKeyVerificationRequestSub[name] ??= c.onKeyVerificationRequest.stream
        .listen((KeyVerification request) async {
          var hidPopup = false;
          request.onUpdate = () {
            if (!hidPopup &&
                {
                  KeyVerificationState.done,
                  KeyVerificationState.error,
                }.contains(request.state)) {
              PluslyApp.router.pop('dialog');
            }
            hidPopup = true;
          };
          request.onUpdate = null;
          hidPopup = true;
          await KeyVerificationDialog(request: request).show(
            PluslyApp.router.routerDelegate.navigatorKey.currentContext ??
                context,
          );
        });
    onLoginStateChanged[name] ??= c.onLoginStateChanged.stream.listen((state) {
      if (state == LoginState.loggedIn) {
        // Re-setup push notifications for new login
        // Wait for full initialization before setting up push
        Future.delayed(const Duration(seconds: 3), () {
          Logs().i('[Matrix] Login complete, setting up push notifications...');
          // FluffyChat-pariteit: geen feature flag meer — background_push.dart
          // regelt registratie.
          backgroundPush?.upAction = false;
          backgroundPush?.setupPush(widget.clients);
          // LOGIN-TIJDENS-REGISTRATIE-FIX: vernieuw óók de distributeur-kant.
          // Zonder dit hield de distributeur (gemeten 2026-10-01) de koppeling
          // naar de oude sessie vast: registered=true, endpoint=saved, en
          // tóch geen enkele push meer na een re-login. registerApp() forceert
          // een verse NEW_ENDPOINT.
          backgroundPush?.herkopelNaLogin();
        });
      }
      final loggedInWithMultipleClients = widget.clients.length > 1;
      if (state == LoginState.loggedOut) {
        _cancelSubs(c.clientName);
        widget.clients.remove(c);
        ClientManager.removeClientNameFromStore(c.clientName, store);
        // De gecachte client weggooien: anders blijft de oude (niet meer
        // ingelogde) client in beeld en opent een volgende push dezelfde
        // database opnieuw. forgetClient sluit nu ook de database.
        unawaited(ClientManager.forgetClient(c.clientName));
        InitWithRestoreExtension.deleteSessionBackup(name);
      }
      if (loggedInWithMultipleClients && state != LoginState.loggedIn) {
        ScaffoldMessenger.of(
          PluslyApp.router.routerDelegate.navigatorKey.currentContext ??
              context,
        ).showSnackBar(
          SnackBar(content: Text(L10n.of(context).oneClientLoggedOut)),
        );

        if (state != LoginState.loggedIn) {
          PluslyApp.router.go('/rooms');
        }
      } else {
        PluslyApp.router.go(
          state == LoginState.loggedIn ? '/rooms' : '/home',
        );
      }
    });
    onUiaRequest[name] ??= c.onUiaRequest.stream.listen(uiaRequestHandler);
    // BADGE-FIXER: sync-watcher — gelezen-kamers die de bridge terugzet op
    // ongelezen worden lokaal gecorrigeerd (zie lib/utils/badge_fixer.dart).
    BadgeFixer.instance.observeClientNamed(name, c);
    if (PlatformInfos.isWeb || PlatformInfos.isLinux) {
      c.onSync.stream.first.then((s) {
        html.Notification.requestPermission();
        onNotification[name] ??= c.onNotification.stream.listen(
          showLocalNotification,
        );
      });
    }
  }

  void _cancelSubs(String name) {
    onRoomKeyRequestSub[name]?.cancel();
    onRoomKeyRequestSub.remove(name);
    onKeyVerificationRequestSub[name]?.cancel();
    onKeyVerificationRequestSub.remove(name);
    onLoginStateChanged[name]?.cancel();
    onLoginStateChanged.remove(name);
    onNotification[name]?.cancel();
    onNotification.remove(name);
    onUiaRequest[name]?.cancel();
    onUiaRequest.remove(name);
    // BadgeFixer-sub voor deze client ook stoppen (bestaat per client).
    BadgeFixer.instance.stopAlles();
  }

  void initMatrix() {
    for (final c in widget.clients) {
      _registerSubs(c.clientName);
    }

    // Update Android home screen widget on init
    if (PlatformInfos.isAndroid) {
      for (final c in widget.clients) {
        try {
          ChatWidgetService.updateWidgetData(c.rooms);
        } catch (e) {
          Logs().e('Failed to update widget data on init', e);
        }
      }
    }

    _initPush();
    createVoipPlugin();
  }

  /// FluffyChat-pariteit: initialiseer push via background_push.dart.
  Future<void> _initPush() async {
    if (!PlatformInfos.isMobile) return;

    backgroundPush = BackgroundPush(this);
    backgroundPush?.setupPush(widget.clients);
  }

  void createVoipPlugin() async {
    if (!AppSettings.experimentalVoip.value) {
      voipPlugin = null;
      return;
    }
    voipPlugin = VoipPlugin(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    Logs().v('AppLifecycleState = $state');
    try {
      PushEventLog().add('lifecycle', {'state': state.name});
    } catch (e, s) {
      AppLogger.warning('PushEventLog levenscyclus toevoegen mislukt', e, s);
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Bij het naar de achtergrond gaan moet de cache van de originele
      // berichtteksten meteen naar schijf, anders gaat hij verloren als het
      // proces wordt beëindigd.
      unawaited(RedactedBodyCache.instance.flush());
    }
    final foreground =
        state != AppLifecycleState.inactive &&
        state != AppLifecycleState.paused;

    final resumedLifecyclePresence = PresenceType.values.firstWhere(
      (x) => x.name == AppSettings.presenceStatus.value,
    );
    for (final client in widget.clients) {
      if (AppSettings.autoMarkUnavailable.value &&
          resumedLifecyclePresence == PresenceType.online) {
        client.syncPresence = state == AppLifecycleState.resumed
            ? resumedLifecyclePresence
            : PresenceType.unavailable;
      }
      if (PlatformInfos.isMobile) {
        client.backgroundSync = foreground;
        client.requestHistoryOnLimitedTimeline = !foreground;
        Logs().v('Set background sync to', foreground);
        // Trigger immediate sync when app returns to foreground
        // so new messages appear instantly instead of waiting for next sync cycle
        if (foreground) {
          unawaited(() async {
            // Er kan nog een bevroren/afgestorven long-poll uit de
            // achtergrondperiode lopen (dode socket; de SDK wacht dan tot de
            // response-timeout van ±40s). oneShotSync() sluit daarop aan:
            // 'If there is an active sync already, wait for the active sync
            // instead'. Een net bericht verscheen daardoor pas nadat dat oude
            // request eindelijk afbrak — seconden tot een minuut later.
            //
            // Oplossing: eerst de vastgelopen sync afbreken, dan een verse
            // sync met servertimeout 0 zodat de server meteen teruggeeft wat
            // er nieuw is. Pas daarna de normale sync-loop weer aanzetten.
            if (client.syncPending) {
              await client.abortSync();
            }
            try {
              await client
                  .oneShotSync(timeout: Duration.zero)
                  .timeout(const Duration(seconds: 10));
              Logs().v('Immediate sync triggered on app resume');
            } finally {
              client.backgroundSync = true;
            }
          }().catchError((e) {
            Logs().w('Failed to sync on resume', e);
          }));
        }
      }
      // Update Android home screen widget when app resumes
      if (foreground && PlatformInfos.isAndroid) {
        try {
          ChatWidgetService.updateWidgetData(client.rooms);
        } catch (e) {
          Logs().e('Failed to update widget data', e);
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // FIX #9: .map() returns lazy Iterable — must iterate to actually cancel
    for (final s in onRoomKeyRequestSub.values) {
      s.cancel();
    }
    for (final s in onKeyVerificationRequestSub.values) {
      s.cancel();
    }
    for (final s in onLoginStateChanged.values) {
      s.cancel();
    }
    for (final s in onNotification.values) {
      s.cancel();
    }
    for (final s in onUiaRequest.values) {
      s.cancel();
    }
    for (final s in _bodyCacheSubs) {
      s.cancel();
    }
    _cachedPasswordClearTimer?.cancel();
    // De cache moet op schijf staan voordat het proces weg is, anders is de
    // originele tekst van een verwijderd bericht verloren.
    unawaited(RedactedBodyCache.instance.flush());
    client.httpClient.close();

    linuxNotifications?.close();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Provider(create: (_) => this, child: widget.child);
  }

  Future<void> dehydrateAction(BuildContext context) async {
    final response = await showOkCancelAlertDialog(
      context: context,
      isDestructive: true,
      title: L10n.of(context).dehydrate,
      message: L10n.of(context).dehydrateWarning,
    );
    if (response != OkCancelResult.ok) {
      return;
    }
    final result = await showFutureLoadingDialog(
      context: context,
      future: client.exportDump,
    );
    final export = result.result;
    if (export == null) return;

    final exportBytes = Uint8List.fromList(const Utf8Codec().encode(export));

    final exportFileName =
        'plusly-export-${DateFormat(DateFormat.YEAR_MONTH_DAY).format(DateTime.now())}.pluslybackup';

    final file = MatrixFile(bytes: exportBytes, name: exportFileName);
    file.save(context);
  }
}

class _AccountBundleWithClient {
  final Client? client;
  final AccountBundle? bundle;

  _AccountBundleWithClient({this.client, this.bundle});
}
