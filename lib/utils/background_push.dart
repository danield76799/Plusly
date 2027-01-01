/*
 *   Famedly
 *   Copyright (C) 2020, 2021 Famedly GmbH
 *   Copyright (C) 2021-2026 Plusly
 *
 *   This program is free software: you can redistribute it and/or modify
 *   it under the terms of the GNU Affero General Public License as
 *   published by the Free Software Foundation, either version 3 of the
 *   License, or (at your option) any later version.
 *
 *   This program is distributed in the hope that it will be useful,
 *   but WITHOUT ANY WARRANTY; without even the implied warranty of
 *   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 *   GNU Affero General Public License for more details.
 *
 *   You should have received a copy of the GNU Affero General Public License
 *   along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_new_badger/flutter_new_badger.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:unifiedpush/unifiedpush.dart';
import 'package:unifiedpush_ui/unifiedpush_ui.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/screen_wake_permission.dart';
import 'package:Pulsly/main.dart';

import 'package:Pulsly/utils/notification_background_handler.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/push_event_log.dart';
import 'package:Pulsly/utils/push_helper.dart';
import 'package:Pulsly/widgets/plusly_app.dart';
import '../config/app_config.dart';
import '../config/setting_keys.dart';
import '../widgets/matrix.dart';

class BackgroundPush {
  static BackgroundPush? _instance;
  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();
  List<Client> clients;
  MatrixState? matrix;
  L10n? l10n;

  Future<void> loadLocale() async {
    final context = matrix?.context;
    l10n ??=
        (context != null ? L10n.of(context) : null) ??
        (await L10n.delegate.load(PlatformDispatcher.instance.locale));
  }

  final pendingTests = <String, Completer<void>>{};

  DateTime? lastReceivedPush;

  bool upAction = false;

  Future<void> initialiseLocalNotifications() async {
    if (PlatformInfos.isAndroid) {
      final androidImpl = _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      androidImpl?.requestNotificationsPermission();
      // Android 14+ (API 34): scherm-aan bij een push vereist een expliciet
      // goedgekeurde USE_FULL_SCREEN_INTENT-toestemming. Voor bericht-apps is
      // die standaard uit; de gebruiker moet hem aanzetten in de
      // app-instellingen.
      //
      // We vragen hier niet meer blind aan: dat opende bij elke app-start
      // de systeeminstellingen, zonder uitleg. We checken alleen en loggen
      // de stand; de gebruiker wordt in de app zelf gewezen (zie
      // ScreenWakePermission en Instellingen -> Meldingen).
      unawaited(
        ScreenWakePermission.canWakeScreen().then((allowed) {
          Logs().i('[Push] scherm-aan bij melding toegestaan: $allowed');
        }),
      );
    }

    await _flutterLocalNotificationsPlugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('notifications_icon'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) => notificationTap(
        response,
        clients: clients,
        router: PluslyApp.router,
        l10n: l10n,
      ),
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
  }

  void _init() async {
    try {
      mainIsolateReceivePort?.listen((message) async {
        try {
          await notificationTap(
            NotificationResponseJson.fromJsonString(message),
            clients: clients,
            router: PluslyApp.router,
            l10n: l10n,
          );
        } catch (e, s) {
          Logs().wtf('Main Notification Tap crashed', e, s);
        }
      });
      if (PlatformInfos.isAndroid) {
        final port = ReceivePort();
        IsolateNameServer.removePortNameMapping('background_tab_port');
        IsolateNameServer.registerPortWithName(
          port.sendPort,
          'background_tab_port',
        );
        port.listen((message) async {
          try {
            await notificationTap(
              NotificationResponseJson.fromJsonString(message),
              clients: clients,
              router: PluslyApp.router,
              l10n: l10n,
            );
          } catch (e, s) {
            Logs().wtf('Main Notification Tap crashed', e, s);
          }
        });
      }
      await initialiseLocalNotifications();
      Logs().v('Flutter Local Notifications initialized');

      if (Platform.isAndroid) {
        // Zorg dat de log klaarstaat VÓÓR de eerste UP-callback binnen kan
        // komen; anders wist een eerste add() vanuit een koude start de
        // bewaarde geschiedenis.
        await PushEventLog().ensureLoaded();
        await UnifiedPush.initialize(
          onNewEndpoint: _newUpEndpoint,
          onRegistrationFailed: (_, i) => _upUnregistered(i),
          onUnregistered: _upUnregistered,
          onMessage: _onUpMessage,
        );
      }
    } catch (e, s) {
      Logs().e('Unable to initialize Flutter local notifications', e, s);
    }
  }

  BackgroundPush._(this.clients) {
    _init();
  }

  /// FluffyChat-pariteit (upstream background_push.dart r142-144): de
  /// clientOnly-factory neemt de HELE client-lijst. Plusly gaf hier eerder
  /// alleen `clients.first` door, waardoor een push voor een tweede account
  /// altijd de eerste client als "opgeloste" client kreeg.
  factory BackgroundPush.clientOnly(List<Client> clients) {
    return _instance ??= BackgroundPush._(clients);
  }

  /// Reset de static singleton. Aangeroepen bij het wisselen van push-systeem
  /// om te voorkomen dat callbacks van de oude instantie blijven hangen.
  static void resetInstance() {
    _instance = null;
  }

  factory BackgroundPush(MatrixState matrix) {
    final instance = BackgroundPush.clientOnly(matrix.widget.clients);
    instance.matrix = matrix;
    return instance;
  }

  Future<void> cancelNotification(Client client, String roomId) async {
    Logs().v('Cancel notification for room', roomId);
    // FluffyChat-pariteit: exact DEZELFDE ID-formule als push_helper's
    // show(). Twee formules voor hetzelfde kanaal betekenen dat een cancel de
    // getoonde melding nooit raakt (blijft staan), of juist de melding van een
    // ánder account wist.
    await _flutterLocalNotificationsPlugin.cancel(
      id: notificationIdFor(client.clientName, roomId),
    );

    // Workaround for app icon badge not updating
    if (Platform.isIOS) {
      final unreadCount = client.rooms
          .where((room) => room.isUnreadOrInvited && room.id != roomId)
          .length;
      if (unreadCount == 0) {
        FlutterNewBadger.removeBadge();
      } else {
        FlutterNewBadger.setBadge(unreadCount);
      }
      return;
    }
  }

  Future<void> setupPusher({
    required Client client,
    String? gatewayUrl,
    String? token,
  }) async {
    if (PlatformInfos.isIOS) {
      //<GOOGLE_SERVICES>await firebase.requestPermission();
    }
    if (PlatformInfos.isAndroid) {
      _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    }
    final appDisplayName = PlatformInfos.clientName;

    final pushers =
        await (client.getPushers().catchError((e) {
          Logs().w('[Push] Unable to request pushers', e);
          return <Pusher>[];
        })) ??
        [];

    // we need the deviceAppId to remove potential legacy pusher
    var deviceAppId = '${AppConfig.pushNotificationsAppId}.${client.deviceID}';
    // appId may only be up to 64 chars as per spec
    if (deviceAppId.length > 64) {
      deviceAppId = deviceAppId.substring(0, 64);
    }
    final thisAppId = deviceAppId;
    if (gatewayUrl == null || token == null) {
      Logs().w('[Push] Missing required push credentials');
      return;
    }

    if (pushers.any(
      (currentPusher) =>
          currentPusher.pushkey == token &&
          currentPusher.data.additionalProperties["client_name"] ==
              client.clientName &&
          currentPusher.kind == 'http' &&
          currentPusher.appId == thisAppId &&
          currentPusher.appDisplayName == appDisplayName &&
          currentPusher.deviceDisplayName == client.deviceName &&
          currentPusher.lang == 'en' &&
          currentPusher.data.url.toString() == gatewayUrl &&
          currentPusher.data.format ==
              AppSettings.pushNotificationsPusherFormat.value &&
          currentPusher.data.additionalProperties['data_message'] ==
              pusherDataMessageFormat,
    )) {
      Logs().i('[Push] Pusher already set for ${client.deviceID}');
      PushEventLog().add('pusher_already_set', {
        'client': client.clientName,
        'topic': token.split('/').last.split('?').first,
      });
      return;
    }

    if (!client.isLogged()) return;

    final legacyPushers = pushers.where(
      (pusher) =>
          pusher.appId == thisAppId || // To migrate older app-id format:
          ((pusher.appId == 'chat.fluffy.fluffychat.data_message' ||
                  pusher.appId == 'chat.fluffy.fluffychat') &&
              pusher.pushkey == token),
    );
    for (final pusher in legacyPushers) {
      try {
        await client.deletePusher(pusher);
        Logs().i('[Push] Removed legacy pusher for ${client.deviceID}');
      } catch (err) {
        Logs().w(
          '[Push] Failed to remove old pusher for ${client.deviceID}',
          err,
        );
      }
    }

    Logs().i('Need to set new pusher for ${client.clientName}');
    try {
      await client.postPusher(
        Pusher(
          pushkey: token,
          appId: thisAppId,
          appDisplayName: appDisplayName,
          deviceDisplayName: PlatformInfos.clientName,
          lang: 'en',
          data: PusherData(
            url: Uri.parse(gatewayUrl),
            format: AppSettings.pushNotificationsPusherFormat.value,
            additionalProperties: {
              "client_name": client.clientName,
              "data_message": pusherDataMessageFormat,
            },
          ),
          kind: 'http',
        ),
        append: true,
      );
      PushEventLog().add('pusher_registered', {
        'client': client.clientName,
        'topic': token.split('/').last.split('?').first,
      });
    } catch (e, s) {
      Logs().e('[Push] Unable to set pushers', e, s);
      PushEventLog().add('pusher_register_failed', {
        'client': client.clientName,
        'error': e.toString().split('\n').first,
      });
    }
  }

  final pusherDataMessageFormat = Platform.isAndroid;

  static bool _wentToRoomOnStartup = false;

  Future<void> setupPush(List<Client> clients) async {
    Logs().d("SetupPush called with ${clients.length} clients");
    this.clients = clients;

    // Check if any client is logged in
    final anyLoggedIn = clients.any(
          (c) => c.onLoginStateChanged.value == LoginState.loggedIn,
        );
    Logs().d("Any client logged in: $anyLoggedIn");
    Logs().d("Is mobile: ${PlatformInfos.isMobile}");
    Logs().d("Matrix is null: ${matrix == null}");
    
    if (!anyLoggedIn || !PlatformInfos.isMobile || matrix == null) {
      Logs().w("SetupPush early return - not logged in or not mobile");
      return;
    }
    final context = matrix?.context;
    if (PlatformInfos.isAndroid &&
        (await UnifiedPush.getDistributors()).isNotEmpty &&
        context != null &&
        context.mounted) {
      // FluffyChat-pariteit: gebruik de moderne UnifiedPushUi-API in plaats
      // van handmatig endpoint/registered-boekhouding. Deze aanpak laat het
      // volledige endpoint-beheer over aan unifiedpush_ui en de onNewEndpoint
      // callback, waardoor de `endpoint=saved / registered=false`-staat na een
      // re-login geen stille push-failure meer kan veroorzaken.
      //
      // ÉÉN VASTE INSTANTIE, GEEN CLIENTNAAM.
      //
      // Hier stond `instances: clients.map((c) => c.clientName)`. Dat is fout
      // op twee manieren, en beide zijn in de praktijk gemeten:
      //
      // 1. clientName is 'Plusly-<millisecondsSinceEpoch>' en wordt bij ELKE
      //    login opnieuw gegenereerd. Elke login is voor de distributeur dus
      //    een NIEUWE instantie met een NIEUW topic. Op het toestel stonden
      //    daardoor vier losse UnifiedPush-topics naast elkaar
      //    (upNmYpWHrFCZ6D, upFU6GBOizOvmt, upfR9OXqdZ2KSO, upXWn3MBVngb0T),
      //    alle vier voor Plusly. De oude blijven eeuwig op de server staan en
      //    worden ook eeuwig door ntfy onderhouden.
      // 2. Deze waarde is óók de `instance` waarmee UnifiedPush de app
      //    terugroept. Een wisselende naam betekent dat een push die op het
      //    oude topic binnenkomt bij geen enkele bestaande registratie hoort.
      //
      // FluffyChat gebruikt hier `['default']`: één vaste naam, één topic,
      // ongeacht hoeveel accounts er ingelogd zijn. De koppeling naar het
      // juiste account loopt via de pusher op de homeserver (die draagt
      // client_name per account), niet via de instantienaam.
      await UnifiedPushUi(
        context: context,
        instances: const ['default'],
        unifiedPushFunctions: UPFunctions(),
        showNoDistribDialog: false,
        onNoDistribDialogDismissed: () {},
      ).registerAppWithDialog();
    } else {
      Logs().i('[Push] No UnifiedPush distributors available on this device');
    }

    // Het endpoint van de distributeur verandert zelden — ntfy geeft bij een
    // her-registratie hetzelfde adres terug. De `onNewEndpoint`-callback gaat
    // dan dus NIET af, en zonder deze stap wordt er nooit een pusher bij de
    // homeserver gezet. Gevolg: een nieuwe login (nieuwe clientnaam) of een
    // accountwissel levert een toestel op dat berichten via sync ontvangt
    // maar nooit een push krijgt. Daarom bij elke start zelf de pusher
    // (laten) controleren; `setupPusher` doet niets als er al een kloppende
    // pusher staat.
    await _herstelPushers(clients);

    // ignore: unawaited_futures
    _flutterLocalNotificationsPlugin.getNotificationAppLaunchDetails().then((
      details,
    ) {
      if (details == null ||
          !details.didNotificationLaunchApp ||
          _wentToRoomOnStartup) {
        return;
      }
      _wentToRoomOnStartup = true;
      final response = details.notificationResponse;
      if (response != null) {
        notificationTap(
          response,
          clients: clients,
          router: PluslyApp.router,
          l10n: l10n,
        );
      }
    });
  }

  /// Zet de pushers op de homeserver opnieuw voor alle ingelogde clients.
  ///
  /// Gedeelde stap van [setupPush] en [herkopelNaLogin]: het endpoint van de
  /// distributeur verandert zelden, dus de `onNewEndpoint`-callback gaat bij
  /// een start of re-login NIET af. Zonder deze stap krijgt een nieuwe client
  /// (nieuwe clientnaam) nooit een pusher en blijven pushes uit.
  Future<void> _herstelPushers(List<Client> clients) async {
    final savedEndpoint = AppSettings.unifiedPushEndpoint.value;
    if (PlatformInfos.isAndroid && savedEndpoint.isNotEmpty) {
      try {
        final gatewayUrl = await _resolveGatewayUrl(savedEndpoint);
        // EERST verouderde pushers opruimen, DAARNA registreren. Zonder
        // deze stap blijft na een re-login de pusher van de oude sessie
        // staan (ander deviceID -> niet gepakt door de legacy-schoonmaak)
        // en blijft de homeserver berichten sturen met een client_name
        // die niet meer ingelogd is.
        final huidigeNamen = clients
            .where((c) => c.isLogged())
            .map((c) => c.clientName)
            .toSet();
        for (final client in clients.where((c) => c.isLogged())) {
          await _verwijderVerouderdePushers(
            client,
            savedEndpoint,
            huidigeNamen,
          );
          await setupPusher(
            client: client,
            gatewayUrl: gatewayUrl,
            token: savedEndpoint,
          );
        }
      } catch (e, s) {
        Logs().w('[Push] Ensuring pusher at startup failed', e, s);
        PushEventLog().add('pusher_ensure_failed', {
          'error': e.toString().split('\n').first,
        });
      }
    }
  }

  /// Verwijdert pushers van Plusly die naar een niet-bestaande sessie wijzen.
  ///
  /// GEMETEN (push-diagnose 05-12-2026): 161/161 payloads droegen de
  /// client_name van de oude okt-sessie; de huidige dec-sessie kreeg geen
  /// enkele push. De oude pusher overleefde een re-login doordat
  /// `legacyPushers` alleen dezelfde appId (zelfde deviceID) opruimt en een
  /// re-login een nieuw deviceID heeft - terwijl ntfy hetzelfde topic
  /// (pushkey) teruggeeft.
  ///
  /// Alleen aanwijsbaar onschadelijk: het pushkey moet het huidige endpoint
  /// zijn (anders raakt dit de pusher van een ANDER toestel van dezelfde
  /// gebruiker), de appId moet van Plusly zijn, en de client_name hoort bij
  /// geen enkele ingelogde sessie.
  Future<void> _verwijderVerouderdePushers(
    Client client,
    String endpoint,
    Set<String> huidigeNamen,
  ) async {
    final pushers = await (client.getPushers().catchError((e) {
      Logs().w('[Push] Unable to request pushers for cleanup', e);
      return <Pusher>[];
    })) ??
        [];
    for (final pusher in pushers) {
      final naam = pusher.data.additionalProperties['client_name']?.toString();
      final vanOns =
          pusher.appId.startsWith(AppConfig.pushNotificationsAppId);
      if (pusher.pushkey == endpoint &&
          vanOns &&
          naam != null &&
          !huidigeNamen.contains(naam)) {
        try {
          await client.deletePusher(pusher);
          Logs().i('[Push] Verouderde pusher ($naam) verwijderd');
          PushEventLog().add('pusher_stale_removed', {
            'client_name': naam,
            'appId': pusher.appId,
          });
        } catch (err) {
          Logs().w('[Push] Verwijderen verouderde pusher mislukt', err);
        }
      }
    }
  }

  /// Verwijdert de pushers van DIT toestel voor de gegeven client, vóór
  /// de logout. GEMETEN (05-12-2026): bij het verwijderen van een
  /// account ruimt de logout-flow alleen lokaal op; de pusher bleef op
  /// de homeserver staan en de server stuurde eeuwig pushes voor de al
  /// verwijderde account naar het ntfy-topic (161/161 payloads in de
  /// dump). Na de logout is de token ongeldig en kan niemand de pusher
  /// nog aanraken — dit is dus het enige moment.
  ///
  /// Alleen pushers met het endpoint van DIT toestel en een Plusly-appId:
  /// een tweede toestel met hetzelfde account heeft een eigen topic
  /// (pushkey) en blijft onaangeroerd.
  Future<void> verwijderPushersVoorLogout(Client client) async {
    final endpoint = AppSettings.unifiedPushEndpoint.value;
    if (endpoint.isEmpty || !client.isLogged()) return;
    try {
      final pushers = await (client.getPushers().catchError((e) {
        Logs().w('[Push] Unable to request pushers before logout', e);
        return <Pusher>[];
      })) ??
          [];
      for (final pusher in pushers) {
        final vanOns =
            pusher.appId.startsWith(AppConfig.pushNotificationsAppId);
        if (vanOns && pusher.pushkey == endpoint) {
          try {
            await client.deletePusher(pusher);
            Logs().i(
              '[Push] Pusher van ${client.clientName} verwijderd bij logout',
            );
            PushEventLog().add('pusher_logout_removed', {
              'client': client.clientName,
              'appId': pusher.appId,
            });
          } catch (err) {
            Logs().w('[Push] Pusher verwijderen bij logout mislukt', err);
          }
        }
      }
    } catch (e, s) {
      Logs().w('[Push] Pusher-opruiming bij logout mislukt', e, s);
    }
  }

  /// Herstelt de UnifiedPush-koppeling ná een nieuwe login.
  ///
  /// GEMETEN GEVAL (2026-10-01, dump ~10:00): bij een re-login of
  /// herinstallatie ontstaat een nieuwe clientname
  /// (Plusly-1790841511153 = timestamp). De pusher-ensure op de homeserver
  /// liep wél, maar de distributeur (Sunup) hield de koppeling naar de OUDE
  /// sessie vast: geregistreerd=true, endpoint=saved, en toch kwam er geen
  /// ÉNIGE push meer (Last push: none) totdat de gebruiker handmatig
  /// "Registreer push notifications" tikte.
  ///
  /// OORZAAK: het endpoint (topic-URL) bleef gelijk, dus `onNewEndpoint`
  /// ging nooit af en er was geen signaal om óók de distributeur-kant te
  /// vernieuwen. De distributeur zelf weet niks van de nieuwe client.
  ///
  /// FIX: na een login de registratie bij de distributeur opnieuw afdwingen.
  /// registerApp() op de bestaande default-instantie vraagt de distributeur
  /// om een verse NEW_ENDPOINT — die vernieuwt zn kant van de koppeling én
  /// triggert (via onNewEndpoint) de pushers. Geen unregister/removeDistri-
  /// butor nodig: het menu hoeft hier niet, alleen een verse registratie.
  ///
  /// Wordt aangeroepen door MatrixState wanneer een client overgaat naar
  /// LoginState.loggedIn (zie widgets/matrix.dart).
  Future<void> herkopelNaLogin() async {
    if (!PlatformInfos.isAndroid) return;
    try {
      final distributor = await UnifiedPush.getDistributor();
      if (distributor == null) {
        Logs().i(
          '[Push] herkopelNaLogin: geen distributeur bewaard; niets te herkoppelen',
        );
        return;
      }
      Logs().i(
        '[Push] herkopelNaLogin: her-registreer bij $distributor na nieuwe login',
      );
      await UnifiedPush.register(instance: 'default');
      Logs().i('[Push] herkopelNaLogin: registratie verstuurd');
    } catch (e, s) {
      Logs().w('[Push] herkopelNaLogin mislukt', e, s);
    }
  }

  /// Bepaalt de Matrix-gateway-URL die bij een UnifiedPush-endpoint hoort.
  /// De distributeur levert een endpoint als `https://ntfy.sh/upXXXX`; daar
  /// hoort de notificatie-URL `<host>/_matrix/push/v1/notify` bij. Zelf
  /// gehoste gateways melden via hun discovery-pagina dat ze 'm zelf
  /// aanbieden (`gateway: matrix`). Lukt dat niet, dan blijft de publieke
  /// UP-gateway staan.
  Future<String> _resolveGatewayUrl(String upEndpoint) async {
    var endpoint =
        'https://matrix.gateway.unifiedpush.org/_matrix/push/v1/notify';
    try {
      final url = Uri.parse(upEndpoint)
          .replace(path: '/_matrix/push/v1/notify', query: '')
          .toString()
          .split('?')
          .first;
      final res = json.decode(
        utf8.decode((await http
                .get(Uri.parse(url))
                .timeout(const Duration(seconds: 10)))
            .bodyBytes),
      );
      if (res['gateway'] == 'matrix' ||
          (res['unifiedpush'] is Map &&
              res['unifiedpush']['gateway'] == 'matrix')) {
        endpoint = url;
      }
    } catch (e) {
      Logs().i(
        '[Push] No self-hosted unified push gateway present: $upEndpoint',
      );
    }
    return endpoint;
  }

  Future<void> _newUpEndpoint(PushEndpoint newPushEndpoint, String i) async {
    final newEndpoint = newPushEndpoint.url;
    upAction = true;
    if (newEndpoint.isEmpty) {
      await _upUnregistered(i);
      return;
    }
    final endpoint = await _resolveGatewayUrl(newEndpoint);
    Logs().i('[Push] UnifiedPush using endpoint $endpoint');
    // Upstream r402-408: registreer een pusher voor ELKE client, niet alleen
    // voor de client die matched met de UnifiedPush-instance-string. In
    // single-account is dat hetzelfde; in multi-account misten de overige
    // accounts anders hun pusher.
    for (final client in clients) {
      try {
        await setupPusher(
          client: client,
          gatewayUrl: endpoint,
          token: newEndpoint,
        );
      } catch (e, st) {
        // Eén mislukte account mag de pusher van de andere niet blokkeren.
        Logs().w('[Push] setupPusher mislukt voor ${client.clientName}', e, st);
      }
    }
    await AppSettings.unifiedPushEndpoint.setItem(newEndpoint);
    await AppSettings.unifiedPushRegistered.setItem(true);
  }

  Future<void> _upUnregistered(String i) async {
    upAction = true;
    Logs().i('[Push] Removing UnifiedPush endpoint...');
    await AppSettings.unifiedPushEndpoint.setItem(
      AppSettings.unifiedPushEndpoint.defaultValue,
    );
    await AppSettings.unifiedPushRegistered.setItem(false);
  }

  Future<void> _onUpMessage(PushMessage pushMessage, String i) async {
    final message = pushMessage.content;
    upAction = true;
    final Map<String, dynamic> data;
    try {
      final decoded = json.decode(utf8.decode(message));
      final notification = decoded is Map ? decoded['notification'] : null;
      if (notification is! Map) {
        Logs().w('[Push] Push zonder notification-payload genegeerd');
        PushEventLog().add('push_invalid_payload', {'instance': i});
        return;
      }
      data = Map<String, dynamic>.from(notification);
    } catch (e, s) {
      Logs().w('[Push] Push-payload kon niet worden gelezen', e, s);
      PushEventLog().add('push_invalid_payload', {'instance': i});
      return;
    }
    // UP may strip the devices list
    data['devices'] ??= [];
    // Instrument (geen gedragswijziging): log dat we de raw push binnen hebben
    // VÓÓR we naar pushHelper gaan. Als pushHelper hangt/crasht zien we
    // in ieder geval 'push_received'.
    PushEventLog().add('push_received', {
      'instance': i,
      'room': data['room_id']?.toString() ?? '',
    });
    try {
      await PushHelper.pushHelper(
        PushNotification.fromJson(data),
        clients: clients,
        l10n: l10n,
        activeRoomId: matrix?.activeRoomId,
        flutterLocalNotificationsPlugin: _flutterLocalNotificationsPlugin,
        instance: i,
      );
    } catch (e, s) {
      Logs().wtf('PushHelper.pushHelper crashed unexpectedly', e, s);
    }
    // Log dat pushHelper helemaal is afgerond (tonen of clearing).
    PushEventLog().add('push', {
      'instance': i,
      'room': data['room_id']?.toString() ?? '',
      'ts': DateTime.now().toIso8601String(),
    });
  }
}

class UPFunctions extends UnifiedPushFunctions {
  final List<String> features = [];

  @override
  Future<String?> getDistributor() async {
    return await UnifiedPush.getDistributor();
  }

  @override
  Future<List<String>> getDistributors() async {
    return await UnifiedPush.getDistributors(features);
  }

  @override
  Future<void> registerApp(String instance) async {
    await UnifiedPush.register(instance: instance, features: features);
  }

  @override
  Future<void> saveDistributor(String distributor) async {
    await UnifiedPush.saveDistributor(distributor);
  }
}

Client? clientFromInstance(String? instance, List<Client> clients) {
  for (final c in clients) {
    if (c.clientName == instance) {
      return c;
    }
  }
  return null;
}
