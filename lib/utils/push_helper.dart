import 'dart:async';
import 'dart:convert';
import 'dart:io' show IOException;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_new_badger/flutter_new_badger.dart';
import 'package:flutter_shortcuts_new/flutter_shortcuts_new.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/utils/app_logger.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/client_download_content_extension.dart';
import 'package:Pulsly/utils/client_manager.dart';
import 'package:Pulsly/utils/foreground_services.dart';
import 'package:Pulsly/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:Pulsly/utils/notification_background_handler.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/push_event_log.dart';
import 'package:Pulsly/utils/push_helper_instrumentation.dart';
import 'package:Pulsly/utils/screen_wake_permission.dart';

const notificationAvatarDimension = 128;

/// Upstream FluffyChat r486-496: `extension on PushNotification`.
extension PushNotificationExtension on PushNotification {
  /// Upstream r487-488: clientName uit de pusher-devicedata.
  String? get clientName =>
      devices?.firstOrNull?.data?.tryGet<String>('client_name');

  /// Upstream r489-495: notificationId afgeleid van clientName + roomId.
  int get notificationId {
    final roomId = this.roomId;
    if (roomId == null || roomId.isEmpty) return 0;
    final name = clientName;
    if (name == null || name.isEmpty) return roomId.hashCode;
    return '${name}_$roomId'.hashCode;
  }
}

/// Lokale helper voor call sites zonder PushNotification-object.
int notificationIdFor(String? clientName, String? roomId) {
  if (roomId == null || roomId.isEmpty) return 0;
  if (clientName == null || clientName.isEmpty) return roomId.hashCode;
  return '${clientName}_$roomId'.hashCode;
}

Future<L10n> loadPushL10n() async {
  return lookupL10n(PlatformDispatcher.instance.locale);
}

class PushHelper {
  final PushNotification notification;
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin;
  late Client client;
  late Event event;
  L10n? l10n;

  /// Laatste tijd waarop de generieke fallbackmelding voor een kamer is
  /// getoond.
  ///
  /// WAAROM DIT NODIG IS. Bij een push-burst (twintig pushes binnen twee
  /// seconden, zoals de ntfy-distributeur na een lange offline-tijd afgeeft)
  /// crashte elke push-verwerking op het database-openen, en elke catch
  /// zette zijn eigen "Nieuw bericht in Plusly"-melding neer. De gebruiker
  /// kreeg er twintig. Eén melding per kamer per minuut is genoeg: het is
  /// een vangnet, geen bericht.
  static final Map<String, DateTime> _fallbackMeldingTijdstip = {};
  static const _fallbackMeldingSperre = Duration(minutes: 1);

  /// Cache voor accounts waarvan de database corrupt is of een lock-fout geeft.
  /// Voorkomt dat een burst van oude pushes de background-isolate herhaaldelijk
  /// laat crashen en zo de hele push-service bevriest.
  static final Map<String, DateTime> _brokenClients = {};
  static const _brokenClientSperre = Duration(minutes: 15);

  /// Mag de generieke fallbackmelding voor [roomId] getoond worden?
  static bool _magFallbackMeldingTonen(String roomId) {
    final now = DateTime.now();
    final vorige = _fallbackMeldingTijdstip[roomId];
    if (vorige != null && now.difference(vorige) < _fallbackMeldingSperre) {
      return false;
    }
    _fallbackMeldingTijdstip[roomId] = now;
    // Onbeperkte groei voorkomen.
    if (_fallbackMeldingTijdstip.length > 500) {
      _fallbackMeldingTijdstip.removeWhere(
        (_, tid) => now.difference(tid) > _fallbackMeldingSperre,
      );
    }
    return true;
  }

  /// Is de fout "dit account is niet ingelogd"?
  ///
  /// Dan is er niets te tonen: de melding zou alleen de gebruiker
  /// misleiden met "open de app om de berichten te lezen" terwijl er
  /// geen berichten zijn.
  static bool _isNotLoggedIn(Object e) =>
      e.toString().contains('Client is not logged in');

  PushHelper._(
    this.notification,
    this.flutterLocalNotificationsPlugin,
  );

  /// Upstream FluffyChat r35-96: pushHelper — 30s-timeout rond de hele
  /// helper, ÉÉN localized fallback-notificatie bij een crash, en de
  /// foreground-service weer stoppen in de finally.
  static Future<void> pushHelper(
    PushNotification notification, {
    List<Client>? clients,
    L10n? l10n,
    String? activeRoomId,
    required FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin,
    String? instance,
  }) async {
    l10n ??= await loadPushL10n();
    try {
      // Upstream r44-51: de timeout geldt voor de HÉLE pipeline —
      // handler bouwen + tonen zitten beide in de getimede future.
      await (
        _newPushHandler(
          notification,
          clients: clients,
          l10n: l10n,
          activeRoomId: activeRoomId,
          flutterLocalNotificationsPlugin: flutterLocalNotificationsPlugin,
          instance: instance,
        ) as Future
      ).timeout(const Duration(seconds: 30));
    } catch (e, s) {
      Logs().e('Push Helper has crashed!', e, s);
      // De fout ook in de push-diagnose zetten. Anders is er geen spoor:
      // de gebruiker ziet alleen de generieke "Nieuw bericht in Plusly"-
      // melding en weet niet wát er misging.
      PushEventLog().add('push_handler_crash', {
        'room': notification.roomId ?? '',
        'error': e.toString().split('\n').first,
        'type': e.runtimeType.toString(),
      });
      // FC-pariteit (r55-63): crash-rapport weggeschreven zodat de
      // Meldingen-instellingen het kunnen tonen. Timeout/IO/ClientException
      // zijn verwachtbaar (netwerk), geen code-bugs — die niet rapporteren.
      if (e is! TimeoutException && e is! IOException) {
        await PushHelperInstrumentation.schrijfCrashRapport(e, s);
      }
      if (notification.roomId != null &&
          !_isNotLoggedIn(e) &&
          _magFallbackMeldingTonen(notification.roomId!)) {
        await flutterLocalNotificationsPlugin.show(
          id: notificationIdFor(notification.clientName, notification.roomId),
          title: l10n.newMessageInFluffyChat,
          body: l10n.openAppToReadMessages,
          notificationDetails: NotificationDetails(
            iOS: DarwinNotificationDetails(
              threadIdentifier: '${notification.clientName}_${notification.roomId}',
            ),
            android: AndroidNotificationDetails(
              AppConfig.pushNotificationsChannelId,
              l10n.incomingMessages,
              number: notification.counts?.unread,
              ticker: l10n.unreadChatsInApp(
                AppConfig.applicationName,
                (notification.counts?.unread ?? 0).toString(),
              ),
              importance: Importance.high,
              priority: Priority.max,
              // Inhoud zichtbaar op het vergrendelde scherm.
              visibility: NotificationVisibility.public,
              // Ook hier: één heads-up per kamer, niet per mislukte push.
              onlyAlertOnce: true,
              shortcutId: notification.roomId,
              category: AndroidNotificationCategory.message,
              groupKey: notification.clientName,
            ),
          ),
        );
        unawaited(ScreenWakePermission.wakeScreen());
      }
      // No more rethrow: prevent killing the background isolate.
    } finally {
      await ForegroundServices.stopService(
        ForegroundServices.backgroundPushService,
      );
    }
  }

  /// Upstream FluffyChat r98-391: _tryPushHelper.
  static FutureOr<PushHelper?> _newPushHandler(
    PushNotification notification, {
    List<Client>? clients,
    L10n? l10n,
    String? activeRoomId,
    required FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin,
    String? instance,
  }) async {
    final helper = PushHelper._(
      notification,
      flutterLocalNotificationsPlugin,
    );
    helper.l10n = l10n;

    final isBackgroundMessage = clients == null;
    Logs().v(
      'Push helper has been started (background=$isBackgroundMessage).',
      notification.toJson(),
    );

    // Upstream r111-123: client-resolutie op basis van de client_name in
    // de pushpayload; alleen als die ontbreekt valt hij terug op de eerste
    // bekende client. De UnifiedPush-instance-string wordt hier niet gebruikt.
    final store = await AppSettings.init();
    final clientName = notification.clientName;
    // Een account dat niet opent mag de push-verwerking niet doden. Vóór
    // deze afscherming crashte de hele handler op een kapotte database
    // (SQLite code 21 op BEGIN IMMEDIATE) en verdwenen daarna ook de
    // meldingen van de gezonde accounts.
    if (clientName != null) {
      final lastBroken = _brokenClients[clientName];
      if (lastBroken != null && DateTime.now().difference(lastBroken) < _brokenClientSperre) {
        Logs().w('Push helper: sla account over (staat in broken-cache): $clientName');
        PushEventLog().add('push_client_broken_cached', {
          'room': notification.roomId ?? '',
          'client': clientName,
        });
        return null;
      }
    }
    Client client;
    try {
      Future<Client> openClient() async {
        return clientName == null
            ? (clients?.first ??
                  (await ClientManager.getClients(
                    initialize: false,
                    store: store,
                  )).first)
            : (clients?.firstWhereOrNull(
                  (client) => client.clientName == clientName,
                ) ??
                await ClientManager.createClient(clientName, store));
      }

      try {
        client = await ClientManager.getLock(clientName ?? '').synchronized(() async {
          return await openClient();
        });
      } catch (e) {
        // De database van dit account kan even op slot staan: de
        // push-isolate opent dezelfde file als de hoofd-isolate, en SQLite
        // geeft dan SQLITE_MISUSE (21) op BEGIN IMMEDIATE. Eén keer
        // proberen na een korte pauze lost dat meestal op.
        Logs().w(
          'Push helper: client openen mislukte, probeer het nogmaals',
          e,
        );
        await Future.delayed(const Duration(seconds: 2));
        client = await ClientManager.getLock(clientName ?? '').synchronized(() async {
          return await openClient();
        });
      }
    } catch (e, s) {
      Logs().e(
        'Push helper: geen client beschikbaar voor deze push, sla over',
        e,
        s,
      );
      if (clientName != null && e.toString().contains('code 21')) {
        _brokenClients[clientName] = DateTime.now();
        Logs().w('Push helper: account $clientName toegevoegd aan broken-cache');
      }
      PushEventLog().add('push_client_failed', {
        'room': notification.roomId ?? '',
        'client': clientName ?? '',
        'error': e.toString().split('\n').first,
      });
      return null;
    }
    if (!client.isLogged()) {
      // GEMETEN (push-diagnose 05-12-2026): 161/161 payloads droegen de
      // client_name van de OUDE sessie (Plusly-1792390469026, okt) terwijl
      // de enige ingelogde sessie Plusly-1796307648315 is (re-login 3 dec).
      // De pusher op de homeserver blijft na een re-login de OUDE
      // client_name dragen en elke push verdween hier als `return null`.
      //
      // Val terug op een ingelogde client: na een re-login is dat
      // dezelfde gebruiker. Bij meerdere accounts beslist de
      // event-resolutie hieronder of de kamer bij die client hoort
      // (niet te vinden → bestaande clearing-tak, zelfde gedrag als
      // hiervoor).
      Client? vervanger;
      try {
        final beschikbaar = clients ??
            await ClientManager.getClients(initialize: false, store: store);
        vervanger = beschikbaar.firstWhereOrNull((c) => c.isLogged());
      } catch (e, s) {
        Logs().w('Push helper: geen ingelogde client voor fallback', e, s);
      }
      if (vervanger == null) {
        Logs().w(
          'Push helper: client ${client.clientName} is niet ingelogd, push genegeerd',
        );
        PushEventLog().add('push_client_not_logged_in', {
          'client': client.clientName,
          'room': notification.roomId ?? '',
        });
        return null;
      }
      Logs().w(
        'Push helper: ${client.clientName} is niet ingelogd; '
        'val terug op ${vervanger.clientName}',
      );
      PushEventLog().add('push_client_fallback', {
        'van': client.clientName,
        'naar': vervanger.clientName,
        'room': notification.roomId ?? '',
      });
      client = vervanger;
    }
    helper.client = client;
    // FC-pariteit (r125): tijdstempel van de laatst ontvangen push bewaren.
    await PushHelperInstrumentation.markeerLaatstePush(client.clientName);

    // Upstream r127: l10n laden vóór het event (gebruikt in de
    // clearing-tak en de samenvattingsmelding).
    l10n ??= await loadPushL10n();
    helper.l10n = l10n;

    // Upstream r129-133: event laden (storeInDatabase: false, zoals upstream).
    Logs().v('Load event...');
    Event? event;
    try {
      event = await ClientManager.getLock(client.clientName).synchronized(() async {
        return await client.getEventByPushNotification(
          notification,
          storeInDatabase: false,
        );
      });
    } catch (e, s) {
      // De Extera-fork van de SDK gooit hier een Exception als het event niet
      // te vinden is; upstream returned null voor clearing-pushes. Behandel
      // 'm als clearing-indicator zodat de hele helper niet crasht.
      Logs().w(
        'Push helper: event kon niet worden opgelost, behandel als clearing',
        e,
        s,
      );
      PushEventLog().add('push_event_unresolvable', {
        'room': notification.roomId ?? '',
        'error': e.toString().split('\n').first,
      });
      event = null;
    }

    // Upstream r135: badge bijwerken.
    try {
      updateAppBadge(notification.counts?.unread ?? 0);
    } catch (e, s) {
      Logs().w('Push helper: badge update failed', e, s);
    }

    if (event == null) {
      // Upstream r137-174: clearing-indicator.
      Logs().v('Notification is a clearing indicator.');
      PushEventLog().add('push_clearing', {
        'room': notification.roomId ?? '',
        'unread': '${notification.counts?.unread ?? 0}',
      });
      if (clients?.length == 1 && (notification.counts?.unread == 0)) {
        await flutterLocalNotificationsPlugin.cancelAll();
      } else {
        // Make sure client is fully loaded and synced before dismiss
        // notifications:
        await ClientManager.getLock(client.clientName).synchronized(() async {
          await client.roomsLoading;
          await client
              .oneShotSync()
              .timeout(const Duration(seconds: 8))
              .catchError((_) => null);
        });

        final activeNotifications = await flutterLocalNotificationsPlugin
            .getActiveNotifications();
        activeNotifications.removeWhere(
          (notification) => notification.groupKey != client.clientName,
        );
        var needsUpdateForSummaryNotification = false;
        for (final activeNotification in activeNotifications) {
          final room = client.rooms.singleWhereOrNull(
            (room) =>
                notificationIdFor(client.clientName, room.id) ==
                activeNotification.id,
          );
          if (room != null && !room.isUnreadOrInvited) {
            flutterLocalNotificationsPlugin.cancel(
              id: activeNotification.id!,
            );
            if (PlatformInfos.isAndroid) {
              needsUpdateForSummaryNotification = true;
            }
          }
        }
        if (needsUpdateForSummaryNotification) {
          await updateSummaryNotification(
            clientName: client.clientName,
            l10n: l10n,
            flutterLocalNotificationsPlugin: flutterLocalNotificationsPlugin,
          );
        }
      }
      return null;
    }

    // Upstream r177-182: client-side push-rule evaluatie. Eerder crashte
    // het bij een null in event/pushRules en belandde de crash in de
    // buitenste catch, waardoor elke push als \"💬 Nieuw bericht in Plusly\"
    // fallback-notificatie werd getoond. Dat veroorzaakte de stapel
    // dubbele meldingen bij elke sync/push-burst. Nu veilig wrappen: bij
    // een crash nemen we de Matrix-default (notify=true) aan zodat de
    // echte room-notificatie wel wordt getoond.
    var notify = true;
    if (client.userID == null) {
      Logs().w('Push helper: userID null, skip pushrule check');
    } else {
      try {
        notify = client.pushruleEvaluator.match(event).notify;
      } catch (e, s) {
        Logs().w('Push helper: push-rule evaluatie gecrasht, neem notify=true aan', e, s);
        PushEventLog().add('push_rule_crash', {
          'room': notification.roomId ?? '',
          'type': event.type,
          'error': '$e',
        });
      }
    }
    if (!notify) {
      Logs().i('Push helper: filtered by client-side push rules.');
      PushEventLog().add('push_rule_filtered', {
        'room': notification.roomId ?? '',
        'type': event.type,
      });
      return null;
    }

    // Upstream r191-196: zit de gebruiker in die room én is de app op de
    // voorgrond, dan geen notificatie.
    if (notification.roomId != null &&
        activeRoomId == notification.roomId &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      Logs().v('Room is in foreground. Stop push helper here.');
      PushEventLog().add('push_suppressed', {
        'room': notification.roomId ?? '',
        'activeRoom': activeRoomId ?? '',
        'lifecycle': WidgetsBinding.instance.lifecycleState.toString(),
      });
      return null;
    }

    helper.event = event;
    if (event.senderId == client.userID) {
      Logs().i('Push helper: eigen bericht — geen notificatie');
      PushEventLog().add('push_own_message', {'room': notification.roomId ?? ''});
      return null;
    }
    PushEventLog().add('push_event', {
      'room': notification.roomId ?? '',
      'type': event.type,
    });
    // Upstream r362-390: toon de notificatie. In de class-based wrapper is dit
    // een methode op de helper; in upstream zit dezelfde code inline na de
    // return van _tryPushHelper. Roep hem hier aan zodat de 30s-timeout in
    // pushHelper de hele pipeline afdekt.
    await helper._showNotification();
    return null;
  }

  /// Upstream r362-390: _showNotification.
  Future<void> _showNotification() async {
    // Upstream r123-145: call-afhandeling.
    if (event.type.startsWith('m.call')) {
      // make sure bg sync is on (needed to update hold, unhold events)
      // prevent over write from app life cycle change
      client.backgroundSync = true;
    }

    if (event.type == EventTypes.CallHangup) {
      client.backgroundSync = false;
    }

    if (event.type.startsWith('m.call') &&
        event.type != EventTypes.CallInvite) {
      Logs().v('Push message is a m.call but not invite. Do not display.');
      return;
    }

    if ((event.type.startsWith('m.call') &&
            event.type != EventTypes.CallInvite) ||
        event.type == 'org.matrix.call.sdp_stream_metadata_changed') {
      Logs().v('Push message was for a call, but not call invite.');
      return;
    }

    l10n ??= await loadPushL10n();
    final matrixLocals = MatrixLocals(l10n!);

    // Upstream r201-210: body-berekening — een nog-versleuteld event toont
    // de generieke tekst; geen retry/ontsleutelings-jacht.
    //
    // Het mislukken van deze ene berekening mag de hele melding niet
    // klappen: anders belandt de gebruiker bij de generieke "Nieuw bericht
    // in Plusly"-fallback in plaats van bij de echte melding met de
    // kamernaam.
    String body;
    try {
      body = event.type == EventTypes.Encrypted
          ? l10n!.newMessageInFluffyChat
          : await event.calcLocalizedBody(
              matrixLocals,
              plaintextBody: true,
              withSenderNamePrefix: false,
              hideReply: true,
              hideEdit: true,
              removeMarkdown: true,
            );
    } catch (e, s) {
      Logs().w('Push helper: body berekenen mislukt, val terug op generiek', e, s);
      PushEventLog().add('push_body_failed', {
        'room': notification.roomId ?? '',
        'error': e.toString().split('\n').first,
        'type': e.runtimeType.toString(),
      });
      body = l10n!.newMessageInFluffyChat;
    }

    final title = event.room.getLocalizedDisplayname(matrixLocals);
    final roomName = event.room.getLocalizedDisplayname(matrixLocals);

    final notificationGroupId = event.room.isDirectChat
        ? 'directChats'
        : 'groupChats';
    final groupName = event.room.isDirectChat
        ? l10n!.directChats
        : l10n!.groups;

    final messageRooms = AndroidNotificationChannelGroup(
      notificationGroupId,
      groupName,
    );
    final roomsChannel = AndroidNotificationChannel(
      event.room.id,
      roomName,
      groupId: notificationGroupId,
    );

    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannelGroup(messageRooms);
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(roomsChannel);

    final notificationId = notificationIdFor(client.clientName, event.room.id);

    final platformChannelSpecifics = await _getPlatformChannelSpecifics(
      notificationId,
      body,
      title,
      roomName,
    );

    // Upstream r368-380: op Android draagt de MessagingStyle al titel én
    // inhoud; title/body worden dan NIET meegestuurd.
    final needsTitleAndBody = !PlatformInfos.isAndroid;

    if (PlatformInfos.isAndroid) {
      // Android 13+: een channel dat alleen door show() zonder eerdere
      // createNotificationChannel() wordt aangemaakt krijgt default
      // Importance.default — geen heads-up, geen geluid, niet zichtbaar in
      // de OS-balk. We reconstrueren 'm hier met Importance.max +
      // bypassDnd + visibility public, in de zekerheid dat het kanaal
      // bestaat met de juiste zichtbaarheid. Idempotent: bestaande
      // channel-instellingen worden overschreven door deze aanroep.
      final androidPlugin = flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      try {
        await androidPlugin?.createNotificationChannel(
          AndroidNotificationChannel(
            AppConfig.pushNotificationsChannelId,
            l10n!.incomingMessages,
            importance: Importance.max,
            enableVibration: true,
            playSound: true,
            showBadge: true,
            enableLights: true,
          ),
        );
      } catch (e, s) {
        // Mag hier nooit crashen; channel-hercreatie is best-effort.
        Logs().e('Push helper: channel recreate failed', e, s);
      }
    }

    final payload = NotificationPushPayload(
      client.clientName,
      event.room.id,
      event.eventId,
    ).toString();

    // We vangen alleen eventuele excepties op zodat we in de log kunnen zien
    // OF Android de notificatie weigerde (PlatformException). Een `void`-return
    // uit `show()` kunnen we niet inspecteren; de fallback hieronder dekt dat.
    Object? shownError;
    try {
      await flutterLocalNotificationsPlugin.show(
        id: notificationId,
        title: needsTitleAndBody ? title : null,
        body: needsTitleAndBody ? body : null,
        notificationDetails: platformChannelSpecifics,
        payload: payload,
      );
      unawaited(ScreenWakePermission.wakeScreen());
    } catch (e, s) {
      shownError = e;
      Logs().e('Push helper: show() threw', e, s);
    }

    // Fallback: removed to prevent duplicate notifications on some Android versions
    // where show() triggers the OS notification but still throws a PlatformException.
    PushEventLog().add('push_show_result', {
      'room': notification.roomId ?? '',
      'id': '$notificationId',
      'result': shownError == null ? 'ok' : 'threw',
      'fallback': 'disabled',
    });

    // BESLISSENDE METING. `show()` geeft op Android geen terugkoppeling: de
    // plugin roept NotificationManager.notify() aan en zegt niets over wat
    // Android daarmee doet. Door direct daarna getActiveNotifications() te
    // lezen weten we of Android de melding heeft OVERGENOMEN. Twee uitkomsten:
    //   actief=ja  → Android houdt 'm vast; staat hij dan toch niet in de
    //                balk, dan blokkeert een systeemlaag (DND-bucket, badge,
    //                of een kanaal dat buiten de app om is uitgezet).
    //   actief=nee → Android heeft de melding direct verworpen. Dan zit het in
    //                de notificatie zelf (stijl, groep, of een id-conflict).
    // Zonder deze meting blijft dat onderscheid giswerk.
    if (PlatformInfos.isAndroid) {
      try {
        final na = await flutterLocalNotificationsPlugin
            .getActiveNotifications();
        final actief = na.any((n) => n.id == notificationId);
        PushEventLog().add('push_active_check', {
          'room': notification.roomId ?? '',
          'id': '$notificationId',
          'actief': actief ? 'ja' : 'nee',
          'totaal': '${na.length}',
        });
      } catch (e) {
        PushEventLog().add('push_active_check', {
          'room': notification.roomId ?? '',
          'id': '$notificationId',
          'actief': 'fout',
        });
      }

      // NA-METING, 3 SECONDEN LATER.
      //
      // `actief=ja` direct na show() bewijst alleen dat Android de melding
      // heeft aangenomen. Het sluit niet uit dat iets hem kort daarna
      // opruimt: de clearing-tak hierboven draait bij ELKE push die geen
      // event oplevert, en die kan een net getoonde melding meenemen
      // (unread==0 in de telling volstaat al). Wat de gebruiker dan ervaart
      // is "de melding is er even en dan weg" — en in de log staat alleen
      // dat hij getoond is.
      //
      // Daarom meten we opnieuw, ruim na de push-afhandeling. Valt actief
      // dan terug naar 'nee', dan heeft de app zelf opgeruimd en is er niets
      // mis met de weergavelaag van Android. Blijft het 'ja', dan houdt
      // Android hem vast en zit het probleem in de weergave/het kanaal.
      // Zonder deze tweede meting is dat onderscheid niet te maken.
      unawaited(
        Future<void>.delayed(const Duration(seconds: 3), () async {
          try {
            final later = await flutterLocalNotificationsPlugin
                .getActiveNotifications();
            final nogActief = later.any((n) => n.id == notificationId);
            PushEventLog().add('push_active_later', {
              'id': '$notificationId',
              'actief': nogActief ? 'ja' : 'nee',
              'totaal': '${later.length}',
            });
          } catch (e, s) {
            AppLogger.debug(
              'PushEventLog push_active_later toevoegen mislukt',
              e,
              s,
            );
          }
        }),
      );
    }

    // Upstream r382-389: groeps-samenvatting op Android bij 2+ actieve
    // meldingen.
    //
    // 23454: op Android 17 verving de summary-notification de individuele
    // meldingen in de OS-balk zodra er binnen enkele seconden meerdere
    // pushes in dezelfde kamer vielen — de gebruiker zag dan alleen de
    // samenvatting, niet de individuele meldingen. We roepen de summary
    // nu alleen aan wanneer er al een actieve notificatie bestaat met
    // dezelfde notificationId (zelfde clientName+room). Een eerste push
    // laat de individuele melding dus ongemoeid in de balk verschijnen.
    if (PlatformInfos.isAndroid) {
      final alreadyActive = await flutterLocalNotificationsPlugin
          .getActiveNotifications();
      final hasSameRoomActive = alreadyActive.any(
        (n) => n.id == notificationId,
      );
      if (hasSameRoomActive) {
        try {
          await updateSummaryNotification(
            clientName: client.clientName,
            l10n: l10n!,
            flutterLocalNotificationsPlugin: flutterLocalNotificationsPlugin,
          );
        } catch (e, s) {
          Logs().w('Push helper: summary notification update failed', e, s);
        }
      }
    }

    Logs().v('Push helper has been completed!');
    PushEventLog().add('push_shown', {
      'room': notification.roomId ?? '',
      'id': '$notificationId',
    });
  }

  /// Upstream r212-360: platform-channel specifics.
  Future<NotificationDetails> _getPlatformChannelSpecifics(
    int notificationId,
    String notificationBody,
    String notificationTitle,
    String roomName,
  ) async {
    // The person object for the android message style notification
    final avatar = event.room.avatar;
    final senderAvatar = event.room.isDirectChat
        ? avatar
        : event.senderFromMemoryOrFallback.avatarUrl;

    // Upstream r218-226: de gesprekseigenaar (ownUser) is de lokale
    // gebruiker; diens avatar hoort op de MessagingStyle-Person.
    final ownUser = event.room.unsafeGetUserFromMemoryOrFallback(
      client.userID ?? '',
    );
    final userAvatarFile = await _getAvatarFile(client, ownUser.avatarUrl);
    final roomAvatarFile = await _getAvatarFile(client, avatar);
    final senderAvatarFile = event.room.isDirectChat
        ? roomAvatarFile
        : await _getAvatarFile(client, senderAvatar);

    final senderName = event.senderFromMemoryOrFallback.calcDisplayname();

    // Show notification
    final newMessage = Message(
      notificationBody,
      event.originServerTs,
      Person(
        bot: event.messageType == MessageTypes.Notice,
        key: event.senderId,
        name: senderName,
        icon: senderAvatarFile == null
            ? null
            : ByteArrayAndroidIcon(senderAvatarFile),
      ),
    );

    MessagingStyleInformation? messagingStyleInformation;
    if (PlatformInfos.isAndroid) {
      try {
        messagingStyleInformation = await AndroidFlutterLocalNotificationsPlugin()
            .getActiveNotificationMessagingStyle(id: notificationId);
      } catch (e, s) {
        Logs().w('Push helper: MessagingStyle ophalen mislukt', e, s);
      }
    }

    if (messagingStyleInformation?.messages != null) {
      final messages = messagingStyleInformation!.messages!;
      final isDuplicate = messages.isNotEmpty &&
          messages.last.text == notificationBody &&
          messages.last.person?.name == senderName;

      if (!isDuplicate) {
        messages.add(newMessage);
      } else {
        Logs().i('Push helper: duplicate message detected in MessagingStyle, skipping add');
      }
    }

    if (PlatformInfos.isAndroid && messagingStyleInformation == null) {
      try {
        await _setShortcut(notificationTitle, roomAvatarFile);
      } catch (e, s) {
        Logs().w('Push helper: shortcut zetten mislukt', e, s);
      }
    }

    final matrixLocals = MatrixLocals(l10n!);

    final androidPlatformChannelSpecifics = AndroidNotificationDetails(
      AppConfig.pushNotificationsChannelId,
      l10n!.incomingMessages,
      number: notification.counts?.unread,
      subText: client.clientName,
      category: AndroidNotificationCategory.message,
      shortcutId: event.room.id,
      // Scherm aanzetten + heads-up/fullscreen bij een lockscreen-push.
      // Zonder dit blijft het scherm uit bij een push; met USE_FULL_SCREEN_INTENT
      // in de manifest en een goedgekeurde permissie (Android 14+) licht het
      // scherm op en verschijnt de notificatie fullscreen.
      fullScreenIntent: true,
      // De inhoud moet op het vergrendelde scherm zichtbaar zijn; anders
      // staat er alleen 'Meldingen ophalen' in plaats van het bericht.
      visibility: NotificationVisibility.public,
      styleInformation:
          messagingStyleInformation ??
          MessagingStyleInformation(
            // Upstream r288-295: de gesprekseigenaar is de lokale gebruiker.
            Person(
              name: ownUser.calcDisplayname(),
              icon: userAvatarFile == null
                  ? null
                  : ByteArrayAndroidIcon(userAvatarFile),
              key: event.room.client.userID,
            ),
            conversationTitle: event.room.isDirectChat ? null : roomName,
            groupConversation: !event.room.isDirectChat,
            messages: [newMessage],
          ),
      ticker: _safeTicker(event, matrixLocals),
      importance: Importance.high,
      priority: Priority.max,
      // Eén heads-up per bericht, niet per push. Bij een push-burst
      // (twintig pushes binnen twee seconden) wordt dezelfde melding
      // steeds opnieuw geplaatst; zonder onlyAlertOnce geeft elke
      // herplaatsing opnieuw een heads-up, waardoor de kaart blijft
      // hangen en blijft piepen.
      onlyAlertOnce: _onlyAlertOnceForRoom(event.room.id),
      // Upstream r310: groepeer per account.
      groupKey: client.clientName,
      // Upstream r311-341: acties ALLEEN op bericht-types, via een switch.
      actions: switch (event.type) {
        EventTypes.Message ||
        EventTypes.Encrypted ||
        EventTypes.Sticker => <AndroidNotificationAction>[
          AndroidNotificationAction(
            PluslyNotificationActions.reply.name,
            l10n!.reply,
            inputs: [
              AndroidNotificationActionInput(label: l10n!.writeAMessage),
            ],
            allowGeneratedReplies: true,
            semanticAction: SemanticAction.reply,
          ),
          AndroidNotificationAction(
            PluslyNotificationActions.markAsRead.name,
            l10n!.markAsRead,
            semanticAction: SemanticAction.markAsRead,
          ),
          AndroidNotificationAction(
            PluslyNotificationActions.mute.name,
            l10n!.muteChat,
            semanticAction: SemanticAction.mute,
          ),
        ],
        _ => null,
      },
    );
    const iOSPlatformChannelSpecifics = DarwinNotificationDetails();
    return NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: iOSPlatformChannelSpecifics,
    );
  }

  /// Veilige ticker: een fout in de tekstberekening mag de melding niet
  /// laten vallen.
  static String? _safeTicker(Event event, MatrixLocals matrixLocals) {
    try {
      return event.calcLocalizedBodyFallback(
        matrixLocals,
        plaintextBody: true,
        withSenderNamePrefix: !event.room.isDirectChat,
        hideReply: true,
        hideEdit: true,
        removeMarkdown: true,
      );
    } catch (e, s) {
      Logs().w('Push helper: ticker berekenen mislukt', e, s);
      return null;
    }
  }

  /// Creates a shortcut for Android platform but does not block displaying the
  /// notification. This is optional but provides a nicer view of the
  /// notification popup.
  Future<void> _setShortcut(String title, Uint8List? avatarFile) async {
    final flutterShortcuts = FlutterShortcuts();
    await flutterShortcuts.initialize(debug: !kReleaseMode);
    await flutterShortcuts.pushShortcutItem(
      shortcut: ShortcutItem(
        id: event.room.id,
        action: AppConfig.inviteLinkPrefix + event.room.id,
        shortLabel: title,
        conversationShortcut: true,
        icon: avatarFile == null ? null : base64Encode(avatarFile),
        shortcutIconAsset: avatarFile == null
            ? ShortcutIconAsset.androidAsset
            : ShortcutIconAsset.memoryAsset,
        isImportant: event.room.isFavourite,
      ),
    );
  }

  static Future<Uint8List?> _getAvatarFile(Client client, Uri? avatar) async {
    try {
      return avatar == null
          ? null
          : await client
                .downloadMxcCached(
                  avatar,
                  thumbnailMethod: ThumbnailMethod.crop,
                  width: notificationAvatarDimension,
                  height: notificationAvatarDimension,
                  animated: false,
                  isThumbnail: true,
                  rounded: true,
                )
                .timeout(const Duration(seconds: 3));
    } catch (e, s) {
      Logs().e('Unable to get avatar picture', e, s);
      return null;
    }
  }
}

/// Upstream r393-402: app-badge bijwerken.
void updateAppBadge(int unreadCount) {
  if (PlatformInfos.isAndroid || PlatformInfos.isMacOS || PlatformInfos.isIOS) {
    if (unreadCount == 0) {
      FlutterNewBadger.removeBadge();
    } else {
      FlutterNewBadger.setBadge(unreadCount);
    }
  }
}

final Map<String, DateTime> _laatsteAlertPerKamer = <String, DateTime>{};
const Duration _burstVenster = Duration(seconds: 8);

/// Eerste bericht (of na een pauze) geeft geluid + heads-up; pas bij een
/// push-burst binnen [_burstVenster] blijft de melding stil bijwerken.
bool _onlyAlertOnceForRoom(String roomId) {
  final nu = DateTime.now();
  final laatste = _laatsteAlertPerKamer[roomId];
  if (laatste != null && nu.difference(laatste) < _burstVenster) {
    return true;
  }
  if (_laatsteAlertPerKamer.length > 500) _laatsteAlertPerKamer.clear();
  _laatsteAlertPerKamer[roomId] = nu;
  return false;
}

/// Upstream r404-441: groeps-samenvattingsmelding op Android.
Future<void> updateSummaryNotification({
  required FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin,
  required String clientName,
  required L10n l10n,
}) async {
  final activeNotifications =
      (await flutterLocalNotificationsPlugin.getActiveNotifications())
          .where((n) => n.groupKey == clientName && n.id != clientName.hashCode)
          .toList();

  if (activeNotifications.length <= 1) {
    await flutterLocalNotificationsPlugin.cancel(id: clientName.hashCode);
    return;
  }

  if (activeNotifications.any(
    (notification) => notification.id == clientName.hashCode,
  )) {
    // Already have a visible summary notification!
    return;
  }

  await flutterLocalNotificationsPlugin.show(
    id: clientName.hashCode,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        AppConfig.pushNotificationsChannelId,
        l10n.incomingMessages,
        groupKey: clientName,
        setAsGroupSummary: true,
        styleInformation: InboxStyleInformation(
          activeNotifications.map((n) => n.body ?? '').toList(),
        ),
        autoCancel: false,
        silent: true,
      ),
    ),
  );
}

class NotificationPushPayload {
  final String? clientName, roomId, eventId;

  NotificationPushPayload(this.clientName, this.roomId, this.eventId);

  factory NotificationPushPayload.fromString(String payload) {
    final parts = payload.split('|');
    if (parts.length != 3) {
      return NotificationPushPayload(null, null, null);
    }
    return NotificationPushPayload(parts[0], parts[1], parts[2]);
  }

  @override
  String toString() => '$clientName|$roomId|$eventId';
}