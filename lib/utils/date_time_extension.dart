import 'package:flutter/material.dart';

import 'package:intl/intl.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';

/// Provides extra functionality for formatting the time.
extension DateTimeExtension on DateTime {
  bool operator <(DateTime other) {
    return millisecondsSinceEpoch < other.millisecondsSinceEpoch;
  }

  bool operator >(DateTime other) {
    return millisecondsSinceEpoch > other.millisecondsSinceEpoch;
  }

  bool operator >=(DateTime other) {
    return millisecondsSinceEpoch >= other.millisecondsSinceEpoch;
  }

  bool operator <=(DateTime other) {
    return millisecondsSinceEpoch <= other.millisecondsSinceEpoch;
  }

  /// Checks if two DateTimes are close enough to belong to the same
  /// environment.
  bool sameEnvironment(DateTime prevTime) =>
      difference(prevTime) < const Duration(hours: 1);

  /// Returns a simple time String.
  String localizedTimeOfDay(BuildContext context) =>
      (MediaQuery.alwaysUse24HourFormatOf(context) ||
          L10n.of(context).alwaysUse24HourFormat == 'true')
      ? DateFormat('HH:mm', L10n.of(context).localeName).format(this)
      : DateFormat('h:mm a', L10n.of(context).localeName).format(this);

  /// Bericht-tijd met optionele seconden (Extera Next: showSeconds-setting).
  String localizedMessageTime(BuildContext context) =>
      AppSettings.showSeconds.value
      ? localizedTimeOfDaySeconds(context)
      : localizedTimeOfDay(context);

  String localizedTimeOfDaySeconds(BuildContext context) =>
      (MediaQuery.alwaysUse24HourFormatOf(context) ||
          L10n.of(context).alwaysUse24HourFormat == 'true')
      ? DateFormat('HH:mm:ss', L10n.of(context).localeName).format(this)
      : DateFormat('h:mm:ss a', L10n.of(context).localeName).format(this);

  /// Vergelijkt twee datums op dagniveau (geen tijdsverschil, geen
  /// zomertijd-drift): gebruikt bij de drijvende datum-chip.
  bool isSameDay(DateTime other) =>
      year == other.year && month == other.month && day == other.day;

  /// Dag/mnd-label voor de drijvende datum-chip: "Vandaag", "Gisteren",
  /// de weekdag (laatste 7 dagen), anders "8 november" (of met jaar).
  String localizedMonthDay(BuildContext context) {
    final now = DateTime.now();

    if (isSameDay(now)) {
      return L10n.of(context).today;
    }
    if (isSameDay(now.subtract(const Duration(days: 1)))) {
      return L10n.of(context).yesterday;
    }

    final sameYear = now.year == year;

    if (sameYear &&
        now.millisecondsSinceEpoch - millisecondsSinceEpoch <
            1000 * 60 * 60 * 24 * 7) {
      return DateFormat.EEEE(
        Localizations.localeOf(context).languageCode,
      ).format(this);
    } else if (sameYear) {
      return DateFormat.MMMMd(
        Localizations.localeOf(context).languageCode,
      ).format(this);
    }
    return DateFormat.yMMMMd(
      Localizations.localeOf(context).languageCode,
    ).format(this);
  }

  /// Volledige gelokaliseerde datum (bijv. "8 november 2026" / "Nov 8, 2026").
  /// Wordt o.a. gebruikt in de datumfilters van de chat-zoekpagina — daar mag
  /// geen losse d-m-j-interpolatie staan, alleen deze gelokaliseerde vorm.
  String localizedDate(BuildContext context) => DateFormat.yMMMd(
        Localizations.localeOf(context).languageCode,
      ).format(this);

  /// Returns [localizedTimeOfDay()] if the ChatTime is today, the name of the week
  /// day if the ChatTime is this week and a date string else.
  String localizedTimeShort(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(year, month, day);
    final diff = today.difference(date).inDays;

    final locale = Localizations.localeOf(context).languageCode;

    if (diff == 0) {
      return DateFormat('HH:mm', locale).format(this);
    } else if (diff == 1) {
      return L10n.of(context).yesterday;
    } else if (diff >= 2 && diff <= 6) {
      return DateFormat.EEEE(locale).format(this).toLowerCase();
    } else {
      return DateFormat('dd-MM-yyyy', locale).format(this);
    }
  }

  /// If the DateTime is today, this returns [localizedTimeOfDay()], if not it also
  /// shows the date.
  /// TODO: Add localization
  String localizedTime(BuildContext context) {
    final now = DateTime.now();

    final sameYear = now.year == year;

    final sameDay = sameYear && now.month == month && now.day == day;

    if (sameDay) return localizedTimeOfDay(context);
    return L10n.of(context).dateAndTimeOfDay(
      localizedTimeShort(context),
      localizedTimeOfDay(context),
    );
  }
}
