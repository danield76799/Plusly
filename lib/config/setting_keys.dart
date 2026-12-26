import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:async/async.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Pulsly/utils/platform_infos.dart';

abstract class SettingKeys {
  static const String appLockKey = 'chat.fluffy.app_lock';
}

enum AppSettings<T> {
  autoLoadMedia<bool>('xyz.plusly.autoLoadMedia', true),
  showAppBadge<bool>('xyz.plusly.showAppBadge', true),
  showCallButton<bool>('xyz.plusly.showCallButton', true),
  showVoiceMessageButton<bool>('xyz.plusly.showVoiceMessageButton', true),
  openAtFirstUnread<bool>('xyz.plusly.openAtFirstUnread', false),
  bubbleCornerRadius<double>('xyz.plusly.bubbleCornerRadius', 8.0),
  showBubbleTail<bool>('xyz.plusly.showBubbleTail', true),
  showReadReceiptAvatars<bool>('xyz.plusly.showReadReceiptAvatars', false),
  showCameraButton<bool>('xyz.plusly.cameraButton', true),
  stickerScale<double>('xyz.plusly.stickerScale', 2),
  wallpaperPath<String>('xyz.plusly.wallpaper_path', ''),
  wallpaperOpacity<double>('xyz.plusly.wallpaper_opacity', 0.9),
  wallpaperBlur<double>('xyz.plusly.wallpaper_blur', 0.0),
  chatBackground<String>('xyz.plusly.chat_background', 'whatsapp'),
  /// JSON-kaart van roomId -> achtergrond-override: 'default' (= globale
  /// instelling volgen), 'none' (bewust geen), of een ingebouwd id.
  chatBackgroundPerRoom<String>('xyz.plusly.chatBackgroundPerRoom', '{}'),
  /// JSON-kaart van roomId -> absoluut pad naar een eigen foto voor die chat.
  chatWallpaperPerRoom<String>('xyz.plusly.chatWallpaperPerRoom', '{}'),
  experimentalJitsi<bool>('xyz.plusly.jitsi', false),
  jitsiDomain<String>('xyz.plusly.jitsi_domain', 'meet.jit.si'),
  applicationName<String>('xyz.plusly.app_name', 'Plusly'),
  logoUrl<String>('xyz.plusly.logo_url', 'https://plusly.im/logo.svg'),
  privacyPolicy<String>('xyz.plusly.privacy', 'https://plusly.im/privacy'),
  tos<String>('xyz.plusly.tos', 'https://plusly.im/terms'),
  website<String>('xyz.plusly.website', 'https://plusly.im'),
  defaultHomeserver<String>('xyz.plusly.default_hs', 'https://mtux.nl'),
  enableMatrixNativeOIDC<bool>('xyz.plusly.enable_matrix_native_oidc', false),
  systemFont<bool>('xyz.plusly.systemFont', false),
  translationTargetLanguage<String>('xyz.plusly.translationTargetLanguage', ''),
  // LLM / AI Features
  llmEnabled<bool>('xyz.plusly.llmEnabled', false),
  llmProvider<String>('xyz.plusly.llmProvider', 'groq'),
  llmPrivacyAccepted<bool>('xyz.plusly.llmPrivacyAccepted', false),
  llmEncryptedRoomConsent<bool>('xyz.plusly.llmEncryptedRoomConsent', false),
  llmShowSmartReplies<bool>('xyz.plusly.llmShowSmartReplies', true),
  llmEnableTranslation<bool>('xyz.plusly.llmEnableTranslation', true),
  latexMath<bool>('xyz.plusly.latexMath', false),
  messageTranslation<bool>('xyz.plusly.messageTranslation', true),
  useLegacyChatListAppBar<bool>('xyz.plusly.legacyAppBar', false),
  chatListCompactMode<bool>('xyz.plusly.chatListCompactMode', false),
  useLegacyNavBar<bool>('xyz.plusly.legacyNavBar', false),
  showSpaceRoomsInGlobalList<bool>(
    'xyz.plusly.showSpaceRoomsInGlobalList',
    true,
  ),
  unifiedPushRegistered<bool>('chat.fluffy.unifiedpush.registered', false),
  unifiedPushEndpoint<String>('chat.fluffy.unifiedpush.endpoint', ''),
  showNoGoogle<bool>('chat.fluffy.show_no_google', false),
  twemojiFont<bool>('xyz.plusly.next.twemojiFont', false),
  checkForUpdates<bool>('xyz.plusly.next.checkForUpdates', true),
  colorSchemeSeed<int>('xyz.plusly.next.colorSchemeSeed', 0x49AFC2),
  hideAvatarsInInvites<bool>('xyz.plusly.next.hideAvatarsInInvites', true),
  displayNavigationRail<bool>('chat.fluffy.displayNavigationRail', false),
  httpProxy<String>('xyz.plusly.next.httpProxy', ''),
  cleanExif<bool>('xyz.plusly.next.cleanExif', true),
  doNotSendIfCantClean<bool>('xyz.plusly.next.doNotSendIfCantClean', true),
  themeMode<String>('xyz.plusly.next.themeMode', 'system'),
  pureBlack<bool>('xyz.plusly.next.pureBlack', false),
  renderHtml<bool>('chat.fluffy.renderHtml', true),
  schemeVariant<int>('xyz.plusly.next.schemeVariant', 0),
  hideRedactedEvents<bool>('chat.fluffy.hideRedactedEvents', false),
  hideUnknownEvents<bool>('chat.fluffy.hideUnknownEvents', true),
  // hideUnimportantStateEvents<bool>(
  //     'chat.fluffy.hideUnimportantStateEvents', true),
  separateChatTypes<bool>('chat.fluffy.separateChatTypes', false),
  /// Toont de netwerkfilterbalk (WhatsApp, Telegram, Signal, ...) boven de
  /// chatlijst. Standaard uit: de gebruiker zet hem zelf aan als hij de
  /// chatlijst per netwerk wil filteren.
  showBridgeFilter<bool>('chat.fluffy.showBridgeFilter', false),
  /// Verstuurt meerdere bestanden als één MSC4274-galerijbericht
  /// (`dm.filament.gallery`) in plaats van losse berichten. Experimenteel:
  /// clients die het niet kennen tonen het als één onbekend bestand.
  useGalleries<bool>('chat.fluffy.useGalleries', false),
  /// Of de gebruiker al is gevraagd het scherm te mogen aanzetten bij een
  /// melding (full-screen intent). Vraagt dit maar een keer, bij de eerste
  /// app-start na de update.
  askedForScreenWake<bool>('chat.fluffy.askedForScreenWake', false),
  autoplayImages<bool>('chat.fluffy.autoplay_images', true),
  sendTypingNotifications<bool>('chat.fluffy.send_typing_notifications', true),
  sendPublicReadReceipts<bool>('chat.fluffy.send_public_read_receipts', true),
  swipeRightToLeftToReply<bool>('chat.fluffy.swipeRightToLeftToReply', true),
  sendOnEnter<bool>('chat.fluffy.send_on_enter', true),
  fontSizeFactor<double>('chat.fluffy.font_size_factor', 1.0),
  messageFontSize<double>('chat.fluffy.message_font_size', 15.0),
  hideMemberChangesInPublicChats<bool>(
    'chat.fluffy.hide_member_changes_in_public_chats',
    false,
  ),
  experimentalVoip<bool>('chat.fluffy.experimental_voip', false),
  showPresences<bool>('chat.fluffy.show_presences', true),
  presenceStatus<String>('xyz.plusly.presence_status', 'online'),
  avatarBorderRadius<double>('xyz.plusly.next.avatarBorderRadius', 1),
  autoMarkUnavailable<bool>('xyz.plusly.next.autoMarkUnavailable', true),
  incomingCallsOnLockScreen<bool>(
    'xyz.plusly.next.incomingCallsOnLockScreen',
    true,
  ),
  pushToTalkHotkey<bool>('xyz.plusly.next.pushToTalkHotkey', false),
  ringtone<String>('xyz.plusly.next.ringtone', 'system'),
  audioRecordingNumChannels<int>('audioRecordingNumChannels', 1),
  audioRecordingAutoGain<bool>('audioRecordingAutoGain', true),
  audioRecordingEchoCancel<bool>('audioRecordingEchoCancel', false),
  audioRecordingNoiseSuppress<bool>('audioRecordingNoiseSuppress', true),
  audioRecordingBitRate<int>('audioRecordingBitRate', 64000),
  audioRecordingSamplingRate<int>('audioRecordingSamplingRate', 44100),
  enableVideoNotes<bool>('xyz.plusly.next.enableVideoNotes', false),
  enableChatFrostedGlass<bool>('xyz.plusly.next.enableChatFrostedGlass', false),
  galleryColumns<int>('xyz.plusly.galleryColumns', 3),
  galleryThumbnailSize<int>('xyz.plusly.galleryThumbnailSize', 128),
  galleryLazyLoading<bool>('xyz.plusly.galleryLazyLoading', false),
  enableAppBarCenterTitle<bool>(
    'xyz.plusly.next.enableAppBarCenterTitle',
    false,
  ),
  enableSoftLogout<bool>('enableSoftLogout', false),
  enableGradient<bool>('enableGradient', true),
  messageStyle<String>('xyz.plusly.messageStyle', 'bubbles'),
  whatsAppGreenOwnBubble<bool>('xyz.plusly.whatsAppGreenOwnBubble', false),
  showSeconds<bool>('xyz.plusly.showSeconds', false),
  doubleTapToReact<bool>('chat.fluffy.double_tap_to_react', false),
  doubleTapReaction<String>('chat.fluffy.double_tap_reaction', '❤️'),
  pushNotificationsGatewayUrl<String>(
    'pushNotificationsGatewayUrl',
    'https://push.plusly.chat/_matrix/push/v1/notify',
  ),
  pushNotificationsPusherFormat<String>(
    'pushNotificationsPusherFormat',
    'event_id_only',
  ),
  shareKeysWith<String>('chat.fluffy.share_keys_with_2', 'all'),
  noEncryptionWarningShown<bool>(
    'chat.fluffy.no_encryption_warning_shown',
    false,
  ),
  displayChatDetailsColumn('chat.fluffy.display_chat_details_column', false);

  final String key;
  final T defaultValue;

  const AppSettings(this.key, this.defaultValue);

  static SharedPreferences get store {
    if (_store == null) {
      throw StateError(
        'SharedPreferences not initialized. '
        'Call AppSettings.init() before accessing settings.',
      );
    }
    return _store!; // Safe: checked above
  }
  static SharedPreferences? _store;

  static Future<SharedPreferences> init({bool loadWebConfigFile = true}) async {
    if (AppSettings._store != null) return AppSettings.store;

    final store = AppSettings._store = await SharedPreferences.getInstance();

    // De oude default van wallpaperOpacity was 0.5 (met daarbovenop een
    // vaste 60% zwarte dim) — de eigen foto was daardoor bijna onzichtbaar.
    // Wie exact de oude default had, krijgt de nieuwe default (0.9).
    final oldOpacity = store.getDouble(AppSettings.wallpaperOpacity.key);
    if (oldOpacity == 0.5) {
      await store.setDouble(AppSettings.wallpaperOpacity.key, 0.9);
    }

    // Migrate wrong datatype for fontSizeFactor
    final fontSizeFactorString = Result(
      () => store.getString(AppSettings.fontSizeFactor.key),
    ).asValue?.value;
    if (fontSizeFactorString != null) {
      Logs().i('Migrate wrong datatype for fontSizeFactor!');
      await store.remove(AppSettings.fontSizeFactor.key);
      final fontSizeFactor = double.tryParse(fontSizeFactorString);
      if (fontSizeFactor != null) {
        await store.setDouble(AppSettings.fontSizeFactor.key, fontSizeFactor);
      }
    }

    if (store.getBool(AppSettings.sendOnEnter.key) == null) {
      await store.setBool(AppSettings.sendOnEnter.key, !PlatformInfos.isMobile);
    }
    if (store.getBool(AppSettings.doubleTapToReact.key) == null) {
      await store.setBool(
        AppSettings.doubleTapToReact.key,
        PlatformInfos.isMobile,
      );
    }
    if (kIsWeb && loadWebConfigFile) {
      try {
        final configJsonString = utf8.decode(
          (await http.get(Uri.parse('config.json'))).bodyBytes,
        );
        final configJson =
            json.decode(configJsonString) as Map<String, Object?>;
        for (final setting in AppSettings.values) {
          if (store.get(setting.key) != null) continue;
          final configValue = configJson[setting.name];
          if (configValue == null) continue;
          if (configValue is bool) {
            await store.setBool(setting.key, configValue);
          }
          if (configValue is String) {
            await store.setString(setting.key, configValue);
          }
          if (configValue is int) {
            await store.setInt(setting.key, configValue);
          }
          if (configValue is double) {
            await store.setDouble(setting.key, configValue);
          }
        }
      } on FormatException catch (_) {
        Logs().v('[ConfigLoader] config.json not found');
      } catch (e) {
        Logs().v('[ConfigLoader] config.json not found', e);
      }
    }

    return store;
  }
}

/// Waarschuwt luisteraars wanneer een instelling verandert, zodat schermen
/// die de instelling gebruiken zichzelf meteen kunnen verversen (zonder te
/// wachten op een sync of app-herstart).
class AppSettingsNotifier {
  static final Map<String, ValueNotifier<int>> _notifiers = {};

  /// Notifier voor een instelling; de waarde verandert bij elke wijziging.
  static ValueNotifier<int> of(String key) =>
      _notifiers.putIfAbsent(key, () => ValueNotifier<int>(0));

  /// Meldt dat een instelling is gewijzigd.
  static void notify(String key) {
    of(key).value++;
  }
}

extension AppSettingsBoolExtension on AppSettings<bool> {
  bool get value {
    final value = Result(() => AppSettings.store.getBool(key));
    final error = value.asError;
    if (error != null) {
      Logs().e(
        'Unable to fetch $key from storage. Removing entry...',
        error.error,
        error.stackTrace,
      );
    }
    return value.asValue?.value ?? defaultValue;
  }

  Future<void> setItem(bool value) async {
    await AppSettings.store.setBool(key, value);
    AppSettingsNotifier.notify(key);
  }
}

extension AppSettingsStringExtension on AppSettings<String> {
  String get value {
    final value = Result(() => AppSettings.store.getString(key));
    final error = value.asError;
    if (error != null) {
      Logs().e(
        'Unable to fetch $key from storage. Removing entry...',
        error.error,
        error.stackTrace,
      );
    }
    return value.asValue?.value ?? defaultValue;
  }

  Future<void> setItem(String value) async {
    await AppSettings.store.setString(key, value);
    AppSettingsNotifier.notify(key);
  }
}

extension AppSettingsIntExtension on AppSettings<int> {
  int get value {
    final value = Result(() => AppSettings.store.getInt(key));
    final error = value.asError;
    if (error != null) {
      Logs().e(
        'Unable to fetch $key from storage. Removing entry...',
        error.error,
        error.stackTrace,
      );
    }
    return value.asValue?.value ?? defaultValue;
  }

  Future<void> setItem(int value) => AppSettings.store.setInt(key, value);
}

extension AppSettingsDoubleExtension on AppSettings<double> {
  double get value {
    final value = Result(() => AppSettings.store.getDouble(key));
    final error = value.asError;
    if (error != null) {
      Logs().e(
        'Unable to fetch $key from storage. Removing entry...',
        error.error,
        error.stackTrace,
      );
    }
    return value.asValue?.value ?? defaultValue;
  }

  Future<void> setItem(double value) => AppSettings.store.setDouble(key, value);
}
