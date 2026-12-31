import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:collection/collection.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_vodozemac/flutter_vodozemac.dart' as vod;
import 'package:matrix/matrix.dart';
import 'package:Pulsly/utils/scheduled_message_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/utils/app_logger.dart';
import 'package:Pulsly/utils/chat_snooze.dart';
import 'package:Pulsly/utils/client_manager.dart';
import 'package:Pulsly/utils/foreground_services.dart';
import 'package:Pulsly/utils/notification_background_handler.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/push_event_log.dart';
import 'package:Pulsly/utils/room_unread_extension.dart';
import 'package:Pulsly/utils/sync_debugger.dart';
import 'package:Pulsly/widgets/error_widget.dart';
import 'config/setting_keys.dart';
import 'utils/app_text_scale.dart';
import 'utils/background_push.dart';
import 'widgets/plusly_app.dart';

ReceivePort? mainIsolateReceivePort;

void main() async {
  // Initialize Flutter bindings first for error handling
  WidgetsFlutterBinding.ensureInitialized();
  if (PlatformInfos.isAndroid) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
  }
  
  try {
    await _initializeApp();
  } catch (e, s) {
    Logs().e('Fatal error during app initialization', e, s);
    
    // Log to console for debugging
    debugPrint('FATAL ERROR: $e');
    debugPrint('Stack trace: $s');
    
    // Show error UI instead of crashing (dark mode compatible)
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: Scaffold(
          backgroundColor: const Color(0xFF1A0F0F),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, color: Color(0xFFFF6B6B), size: 64),
                  const SizedBox(height: 16),
                  const Text(
                    'Oops! Something went wrong',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE0E0E0),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${AppConfig.applicationName} could not start. Please try restarting the app.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFBDBDBD)),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2D1F1F),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Error: $e',
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: Color(0xFFE0E0E0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _initializeApp() async {
  Logs().i('Welcome to ${AppConfig.applicationName}! Wonderhoy!!');

  if (PlatformInfos.isAndroid) {
    final port = mainIsolateReceivePort = ReceivePort();
    IsolateNameServer.removePortNameMapping(AppConfig.mainIsolatePortName);
    IsolateNameServer.registerPortWithName(
      port.sendPort,
      AppConfig.mainIsolatePortName,
    );
    await waitForPushIsolateDone();
  }

  // Cap Flutter's decoded bitmap cache on mobile so image-heavy chats stay
  // well below Android/iOS low-memory-killer thresholds.
  if (PlatformInfos.isMobile) {
    final imageCache = PaintingBinding.instance.imageCache;
    if (imageCache.maximumSize > 200) {
      imageCache.maximumSize = 200;
    }
    const maxCacheBytes = 80 * 1024 * 1024; // 80 MB
    if (imageCache.maximumSizeBytes > maxCacheBytes) {
      imageCache.maximumSizeBytes = maxCacheBytes;
    }
  }

  FlutterForegroundTask.initCommunicationPort();

  await vod.init(wasmPath: './assets/assets/vodozemac/');

  Logs().nativeColors = !PlatformInfos.isIOS;
  final store = await AppSettings.init();

  // Lees-override hydrateren VÓÓR er iets van UI bouwt. De chatlijst en de
  // badge lezen `isEffectivelyUnreadSync`, en dat is puur in-memory. Zonder
  // deze regel is de override na elke koude start leeg en valt de UI terug
  // op de SDK-teller — precies waar de bridge hem terugzet. Zie
  // lib/utils/room_unread_extension.dart.
  await RoomUnreadX.hydrate();
  await ChatSnoozeService.hydrate();

  // De app-brede tekstschaal begint op de BEWAARDE waarde, zodat een
  // herstart de gekozen maat meteen toont. De notifier is de brug naar de
  // widget-tree; AppSettings blijft de bron van waarheid.
  appTextScale.value = AppSettings.fontSizeFactor.value;

  // FluffyChat-pariteit (upstream main.dart r81-105): een engine die in
  // background-fetch mode start, is er één zonder Activity. Detecteer dat
  // vóór de zware initialisatie, zodat de foreground-service het HELE
  // koude-start-venster beschermt en niet alleen de staart.
  //
  // Let op: een koud gestarte push-engine meldt NIET altijd `detached`.
  // Flutter vult lifecycleState alleen bij een Activity
  // (services/binding.dart:295 readInitialLifecycleStateFromNativeWindow
  // stopt zolang initialLifecycleState leeg is), dus in de headless engine
  // van UnifiedPushService.getEngine() blijft de state NULL. Upstream's
  // `detached == lifecycleState` evalueert dan false en de hele tak wordt
  // overgeslagen. Omdat upstream vrijwel altijd via FCM loopt, raakt zijn
  // UnifiedPush-tak die situatie zelden; hier is het de normale koude start.
  final lifecycleState = WidgetsBinding.instance.lifecycleState;
  final isBackgroundFetch = PlatformInfos.isAndroid &&
      (lifecycleState == null ||
          lifecycleState == AppLifecycleState.detached);

  // Instrument (geen gedragswijziging): elke start logt de effectieve
  // lifecycle-state, zodat een volgende dump zelf bewijst welke tak een
  // koude start nam in plaats van dat we dat moeten afleiden.
  try {
    await PushEventLog().ensureLoaded();
    PushEventLog().add('init', {
      'startup_state': '${lifecycleState ?? 'null'}',
      'branch': isBackgroundFetch ? 'background' : 'foreground',
    });
  } catch (e, s) {
    AppLogger.warning('PushEventLog init bij opstarten mislukt', e, s);
  }

  // Opruimen zodra we weten dat dit een foreground-start is. We doen dit
  // vóór ClientManager.getClients() zodat een eventuele achtergebleven
  // "Berichten laden"-melding direct verdwijnt, zonder dat de gebruiker
  // moet wachten tot de zware initialisatie klaar is.
  if (!isBackgroundFetch) {
    await ForegroundServices.reconcileOnForegroundStart();
  }

  if (isBackgroundFetch) {
    // De foreground-service is er om het proces te beschermen: Android kan
    // een achtergrond-proces wegvagen terwijl de client nog initialiseert,
    // en dan verschijnt de berichtmelding nooit. MAAR: hij toont ook een
    // melding ("Meldingen ophalen") die de gebruiker bij elke push ziet.
    //
    // Daarom starten we de service pas als de initialisatie ONTREEKELIJK
    // lang duurt. Op een normale koude start is Hive + de client in een
    // paar seconden klaar en is de service helemaal niet nodig — en dus
    // ook geen melding. Duurt het wél lang (trage telefoon, grote
    // database, zwak netwerk), dan start de service alsnog en beschermt
    // hij het proces.
    //
    // Gestopt wordt de service in push_helper.dart (finally), net als
    // upstream push_helper.dart r93-94.
    final initStart = DateTime.now();
    var initKlaar = false;
    final initFuture = ClientManager.getClients(store: store);

    final serviceTimer = Timer(const Duration(seconds: 5), () async {
      if (initKlaar) return;
      Logs().i(
        '[Main] Init duurt langer dan 5s: foreground-service start',
      );
      await ForegroundServices.startService(
        ForegroundServices.backgroundPushService,
      );
      // De init was inmiddels klaar: dan is de service niet meer nodig
      // en stoppen we hem meteen (anders blijft de melding tot de
      // watchdog hem opkapt).
      if (initKlaar) {
        await ForegroundServices.stopService(
          ForegroundServices.backgroundPushService,
        );
      }
    });

    final clients = await initFuture;
    initKlaar = true;
    serviceTimer.cancel();
    try {
      PushEventLog().add('init_done', {
        'ms': '${DateTime.now().difference(initStart).inMilliseconds}',
        'service': 'lazy',
      });
    } catch (e, s) {
      AppLogger.warning('PushEventLog init_done mislukt', e, s);
    }

    // Do not send online presences when app is in background fetch mode.
    for (final client in clients) {
      client.backgroundSync = false;
      client.syncPresence = PresenceType.offline;
    }

    // FluffyChat-pariteit: in background-fetch mode initialiseert
    // BackgroundPush.clientOnly() de lokale notificaties en UnifiedPush.
    Logs().i('[Main] Background-fetch mode, background push service');
    BackgroundPush.clientOnly(clients);
    // To start the flutter engine afterwards we add an custom observer.
    WidgetsBinding.instance.addObserver(AppStarter(clients, store));
    Logs().i(
      '${AppConfig.applicationName} started in background-fetch mode. No GUI will be created unless the app is no longer detached.',
    );
    return;
  }

  final clients = await ClientManager.getClients(store: store);

  // Flush eventuele overdue geplande berichten, best-effort en zonder UI-blokkering.
  Future.microtask(() async {
    try {
      await ScheduledMessageManager.flush(
        clients: {for (final c in clients) c.clientName: c},
      );
    } catch (e, s) {
      // Best-effort, maar niet spoorloos: een blijvende flush-fout moet in
      // de diagnose zichtbaar zijn zonder de UI te blokkeren.
      AppLogger.warning('Scheduled messages flush bij opstarten mislukt', e, s);
    }
  });

  // Foreground-timer: controleer elke 30s op due geplande berichten en
  // verstuur ze met de al-open clients (geen achtergrond-isolate, dus geen
  // SQLite lock-conflict). Stopt nooit expliciet — de timer is gebonden aan
  // het proces en wordt met de app weggegooid.
  Timer.periodic(const Duration(seconds: 30), (_) async {
    try {
      await ScheduledMessageManager.flush(
        clients: {for (final c in clients) c.clientName: c},
      );
    } catch (e, s) {
      // best-effort, maar loggen zodat een terugkerende fout opvalt
      AppLogger.warning('Scheduled messages flush-timer mislukt', e, s);
    }
  });

  for (final client in clients) {
    client.syncPresence = PresenceType.values.firstWhere(
      (x) => x.name == AppSettings.presenceStatus.value,
    );
    // Start sync debugging for first client
    if (client == clients.first) {
      SyncDebugger().startMonitoring(client);
    }
  }

  // Started in foreground mode.
  Logs().i(
    '${AppConfig.applicationName} started in foreground mode. Rendering GUI...',
  );
  // Een service die een vorige levenscyclus niet heeft kunnen afronden
  // ("Plusly / Berichten laden") ruimt hier op: de gebruiker kijkt nu naar
  // de app, dus die melding is verouderd. Zie reconcileOnForegroundStart.
  //
  // NB: reconcile is al een keer gelopen direct na het bepalen van
  // isBackgroundFetch; deze herhaalde aanroep is een extra vangnet voor het
  // geval de eerste omzeild werd of de service tussendoor is gestart.
  await ForegroundServices.reconcileOnForegroundStart();
  await startGui(clients, store);
}

/// Fetch the pincode for the applock and start the flutter engine.
Future<void> startGui(List<Client> clients, SharedPreferences store) async {
  // Fetch the pin for the applock if existing for mobile applications, in
  // parallel with preloading the first client's rooms and account data so
  // cold start latency is minimized.
  Future<String?> loadPin() async {
    if (!PlatformInfos.isMobile) return null;
    try {
      return await const FlutterSecureStorage().read(
        key: SettingKeys.appLockKey,
      );
    } catch (e, s) {
      Logs().d('Unable to read PIN from Secure storage', e, s);
      return null;
    }
  }

  final firstClient = clients.firstOrNull;
  final (pin, _, _) = await (
    loadPin(),
    firstClient?.roomsLoading ?? Future<void>.value(),
    firstClient?.accountDataLoading ?? Future<void>.value(),
  ).wait;

  ErrorWidget.builder = (details) => PluslyErrorWidget(details);
  Logs().w("${clients.length} clients");
  runApp(PluslyApp(clients: clients, pincode: pin, store: store));
}

/// Watches the lifecycle changes to start the application when it
/// is no longer detached.
class AppStarter with WidgetsBindingObserver {
  final List<Client> clients;
  final SharedPreferences store;
  bool guiStarted = false;

  AppStarter(this.clients, this.store);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (guiStarted) return;
    if (state == AppLifecycleState.detached) return;

    Logs().i(
      '${AppConfig.applicationName} switches from the detached background-fetch mode to ${state.name} mode. Rendering GUI...',
    );
    // Switching to foreground mode needs to reenable send online sync presence.
    for (final client in clients) {
      client.backgroundSync = true;
      client.syncPresence = PresenceType.values.firstWhere(
        (x) => x.name == AppSettings.presenceStatus.value,
      );
    }
    // De background-fetch-service heeft zijn werk gedaan zodra er een GUI
    // komt. Zonder dit blijft de laadmelding staan als de push-afronding
    // nooit liep (zie reconcileOnForegroundStart).
    unawaited(ForegroundServices.reconcileOnForegroundStart());
    startGui(clients, store);
    // We must make sure that the GUI is only started once.
    guiStarted = true;
  }
}
