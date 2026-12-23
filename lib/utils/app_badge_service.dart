import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/utils/app_logger.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/utils/room_unread_extension.dart';

/// Houdt het unread-badge op het app-icoon bij.
///
/// SchildiChat/WhatsApp tonen het aantal ongelezen CHATS (niet het aantal
/// berichten) als badge op het launcher-icoon. De telling gebruikt dezelfde
/// effectieve ongelezen-predicate als de chatlijst, zodat de badge en de
/// in-app-tellers niet uit elkaar lopen.
class AppBadgeService {
  AppBadgeService._();

  static final AppBadgeService instance = AppBadgeService._();

  int? _lastCount;
  bool _updating = false;
  bool _again = false;

  int countFor(Client client) {
    if (!AppSettings.showAppBadge.value) return 0;
    return client.rooms
        .where(
          (room) =>
              !room.isSpace &&
              (room.isEffectivelyUnreadSync ||
                  room.membership == Membership.invite),
        )
        .length;
  }

  Future<void> updateFromClient(Client client) async {
    if (!PlatformInfos.isMobile) return;
    if (_updating) {
      _again = true;
      return;
    }
    _updating = true;
    try {
      do {
        _again = false;
        final count = countFor(client);
        if (count == _lastCount) continue;
        _lastCount = count;
        try {
          if (await AppBadgePlus.isSupported()) {
            await AppBadgePlus.updateBadge(count);
          }
        } catch (e, s) {
          AppLogger.warning('App-badge bijwerken mislukt', e, s);
        }
      } while (_again);
    } finally {
      _updating = false;
    }
  }

  Future<void> setEnabled(bool enabled, Client client) async {
    await AppSettings.showAppBadge.setItem(enabled);
    _lastCount = null;
    await updateFromClient(client);
  }
}
