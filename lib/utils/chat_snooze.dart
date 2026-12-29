import 'dart:async';

import 'package:flutter/material.dart';

import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';

/// Beheert tijdelijk gesnoozede chats (verbergen uit de inbox tot een gekozen
/// tijdstip, waarna de chat automatisch weer verschijnt).
class ChatSnoozeService {
  static const String _prefsPrefix = 'plusly_snooze_until_v1_';
  static final Map<String, DateTime> _cache = {};
  static Timer? _expiryTimer;

  /// Verhoogt bij elke wijziging of verlopen snooze zodat de chatlijst direct
  /// kan hertekenen.
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static String _key(String roomId) => '$_prefsPrefix$roomId';

  /// Laadt alle actieve snoozes uit SharedPreferences in het geheugen.
  static Future<void> hydrate() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    _cache.clear();
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_prefsPrefix)) continue;
      final iso = prefs.getString(key);
      if (iso == null || iso.isEmpty) continue;
      try {
        final until = DateTime.parse(iso);
        if (until.isAfter(now)) {
          _cache[key.substring(_prefsPrefix.length)] = until;
        } else {
          await prefs.remove(key);
        }
      } catch (_) {
        await prefs.remove(key);
      }
    }
    _scheduleNextExpiry();
    version.value++;
  }

  /// Synchrone check of [roomId] op dit moment gesnoozed is.
  static bool isSnoozed(String roomId, {DateTime? now}) {
    final until = _cache[roomId];
    if (until == null) return false;
    final current = now ?? DateTime.now();
    if (!until.isAfter(current)) {
      _cache.remove(roomId);
      unawaited(_removePref(roomId));
      return false;
    }
    return true;
  }

  /// Tijdstip tot wanneer [roomId] gesnoozed is, of null als niet gesnoozed.
  static DateTime? snoozedUntil(String roomId, {DateTime? now}) {
    if (!isSnoozed(roomId, now: now)) return null;
    return _cache[roomId];
  }

  /// Stelt een snooze in voor [roomId], of heft deze op wanneer [until] null is.
  static Future<void> setSnooze(String roomId, DateTime? until) async {
    final prefs = await SharedPreferences.getInstance();
    if (until == null || !until.isAfter(DateTime.now())) {
      _cache.remove(roomId);
      await prefs.remove(_key(roomId));
    } else {
      _cache[roomId] = until;
      await prefs.setString(_key(roomId), until.toIso8601String());
    }
    _scheduleNextExpiry();
    version.value++;
  }

  static Future<void> _removePref(String roomId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(roomId));
  }

  static void _scheduleNextExpiry() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (_cache.isEmpty) return;

    final now = DateTime.now();
    DateTime? earliest;
    for (final dt in _cache.values) {
      if (earliest == null || dt.isBefore(earliest)) {
        earliest = dt;
      }
    }
    if (earliest == null) return;

    final delay = earliest.difference(now);
    final safeDelay = delay.isNegative
        ? const Duration(milliseconds: 250)
        : delay + const Duration(milliseconds: 250);
    _expiryTimer = Timer(safeDelay, () {
      final expiredIds = <String>[];
      final checkNow = DateTime.now();
      _cache.forEach((id, until) {
        if (!until.isAfter(checkNow)) expiredIds.add(id);
      });
      for (final id in expiredIds) {
        _cache.remove(id);
        unawaited(_removePref(id));
      }
      if (expiredIds.isNotEmpty) {
        version.value++;
      }
      _scheduleNextExpiry();
    });
  }

  /// Slimme snooze-keuzes op basis van het huidige tijdstip.
  static List<({String id, DateTime until})> snoozePresets(DateTime now) {
    DateTime at(int days, int hour) =>
        DateTime(now.year, now.month, now.day + days, hour);
    final daysUntilMonday = 8 - now.weekday;
    return [
      (id: 'one_hour', until: now.add(const Duration(hours: 1))),
      if (now.hour < 17) (id: 'this_evening', until: at(0, 19)),
      (id: 'tomorrow_morning', until: at(1, 8)),
      if (daysUntilMonday > 1)
        (id: 'next_monday', until: at(daysUntilMonday, 8)),
    ];
  }

  static void debugClear() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _cache.clear();
  }
}

/// Opent een bottom sheet om een chat te snoozen, of heft een actieve snooze op.
Future<void> showSnoozeChatSheet(BuildContext context, Room room) async {
  final l10n = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);

  if (ChatSnoozeService.isSnoozed(room.id)) {
    await ChatSnoozeService.setSnooze(room.id, null);
    messenger.showSnackBar(SnackBar(content: Text(l10n.chatUnsnoozed)));
    return;
  }

  final now = DateTime.now();
  final presets = ChatSnoozeService.snoozePresets(now);
  final locale = Localizations.localeOf(context).toLanguageTag();

  String presetLabel(String id) {
    switch (id) {
      case 'one_hour':
        return l10n.snoozeOneHour;
      case 'this_evening':
        return l10n.snoozeThisEvening;
      case 'tomorrow_morning':
        return l10n.snoozeTomorrowMorning;
      case 'next_monday':
        return l10n.snoozeNextMonday;
      default:
        return l10n.snoozeChat;
    }
  }

  String formatUntil(DateTime dt) =>
      DateFormat('EEE HH:mm', locale).format(dt);

  final picked = await showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final preset in presets)
            ListTile(
              leading: const Icon(Icons.snooze),
              title: Text(presetLabel(preset.id)),
              trailing: Text(formatUntil(preset.until)),
              onTap: () => Navigator.of(sheetContext).pop(preset.until),
            ),
          ListTile(
            leading: const Icon(Icons.edit_calendar_outlined),
            title: Text(l10n.snoozeChooseDateTime),
            onTap: () => Navigator.of(sheetContext).pop(DateTime(0)),
          ),
        ],
      ),
    ),
  );

  if (picked == null || !context.mounted) return;

  DateTime? target = picked;
  if (target.year == 0) {
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (time == null || !context.mounted) return;
    target = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!target.isAfter(DateTime.now())) return;
  }

  await ChatSnoozeService.setSnooze(room.id, target);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        '${l10n.snoozeChat}: ${formatUntil(target)}',
      ),
    ),
  );
}
