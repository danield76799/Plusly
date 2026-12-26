import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'app_config.dart';

abstract class FluffyThemes {
  static const double columnWidth = 400.0;

  static const double navRailWidth = 80.0;

  static bool isColumnModeByWidth(double width) =>
      width > columnWidth * 2 + navRailWidth;

  static bool isColumnMode(BuildContext context) =>
      isColumnModeByWidth(MediaQuery.sizeOf(context).width);

  static bool isThreeColumnMode(BuildContext context) =>
      MediaQuery.sizeOf(context).width > FluffyThemes.columnWidth * 3.5;

  static LinearGradient backgroundGradient(BuildContext context, int alpha) {
    final colorScheme = Theme.of(context).colorScheme;
    return LinearGradient(
      begin: Alignment.topCenter,
      colors: [
        colorScheme.primaryContainer.withAlpha(alpha),
        colorScheme.secondaryContainer.withAlpha(alpha),
        colorScheme.tertiaryContainer.withAlpha(alpha),
        colorScheme.primaryContainer.withAlpha(alpha),
      ],
    );
  }

  static const Duration animationDuration = Duration(milliseconds: 300);
  static const Curve animationCurve = Curves.easeInOut;

  static ThemeData buildTheme(
    BuildContext context,
    Brightness brightness, [
    Color? seed,
    DynamicSchemeVariant? variant,
    bool? pureBlack,
    bool? twemoji,
  ]) {
    final extraDarkColors = (brightness == Brightness.dark && pureBlack == true)
        ? {
            'surface': const Color.fromARGB(255, 0, 0, 0),
            'surfaceBright': const Color.fromARGB(255, 0, 0, 0),
            'surfaceContainer': const Color.fromARGB(255, 11, 11, 11),
            'surfaceContainerHigh': const Color.fromARGB(255, 22, 22, 22),
            'surfaceContainerHighest': const Color.fromARGB(255, 22, 22, 22),
            'surfaceContainerLow': const Color.fromARGB(255, 11, 11, 11),
            'surfaceContainerLowest': const Color.fromARGB(255, 8, 8, 8),
            'surfaceDim': const Color.fromARGB(255, 0, 0, 0),
            'surfaceTint': const Color.fromARGB(255, 11, 11, 11),
          }
        : {};

    // WhatsApp-palet: vaste kleuren in plaats van dynamische Material-You-
    // kleuren van het behang, zodat de app er op elk toestel uitziet als
    // WhatsApp. De basis blijft fromSeed voor de rolletjes die we niet
    // benoemen (tertiary, error, containers), daarna forceren we de
    // zichtbare WhatsApp-tokens.
    final whatsAppScheme = ColorScheme.fromSeed(
      brightness: brightness,
      seedColor: const Color(0xFF00A884),
      dynamicSchemeVariant: variant ?? DynamicSchemeVariant.tonalSpot,
    );
    final colorScheme = (brightness == Brightness.light
            ? whatsAppScheme.copyWith(
                primary: const Color(0xFF008069),
                onPrimary: Colors.white,
                primaryContainer: const Color(0xFFD9FDD3),
                onPrimaryContainer: const Color(0xFF111B21),
                secondary: const Color(0xFF00A884),
                onSecondary: Colors.white,
                surface: const Color(0xFFFFFFFF),
                onSurface: const Color(0xFF111B21),
                onSurfaceVariant: const Color(0xFF667781),
                outline: const Color(0xFFE9EDEF),
                outlineVariant: const Color(0xFFE9EDEF),
              )
            : whatsAppScheme.copyWith(
                primary: const Color(0xFF00A884),
                onPrimary: Colors.white,
                primaryContainer: const Color(0xFF005C4B),
                onPrimaryContainer: const Color(0xFFE9EDEF),
                secondary: const Color(0xFF00A884),
                onSecondary: Colors.white,
                surface: const Color(0xFF111B21),
                onSurface: const Color(0xFFE9EDEF),
                onSurfaceVariant: const Color(0xFF8696A0),
                outline: const Color(0xFF222D34),
                outlineVariant: const Color(0xFF222D34),
              ))
        .copyWith(
          surface: extraDarkColors['surface'],
          surfaceBright: extraDarkColors['surfaceBright'],
          surfaceContainer: extraDarkColors['surfaceContainer'],
          surfaceContainerHigh: extraDarkColors['surfaceContainerHigh'],
          surfaceContainerHighest: extraDarkColors['surfaceContainerHighest'],
          surfaceContainerLow: extraDarkColors['surfaceContainerLow'],
          surfaceContainerLowest: extraDarkColors['surfaceContainerLowest'],
          surfaceDim: extraDarkColors['surfaceDim'],
          surfaceTint: extraDarkColors['surfaceTint'],
        );
    // WhatsApp-kop: donkergroen in licht, puur zwart in AMOLED-donker, anders leigrijs.
    final isPureBlackDark = brightness == Brightness.dark && pureBlack == true;
    final headerColor = brightness == Brightness.light
        ? const Color(0xFF008069)
        : isPureBlackDark
        ? Colors.black
        : const Color(0xFF1F2C34);
    final onHeaderColor = brightness == Brightness.light
        ? Colors.white
        : const Color(0xFFE9EDEF);
    final isColumnMode = FluffyThemes.isColumnMode(context);
    return ThemeData(
      visualDensity: VisualDensity.standard,
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isPureBlackDark ? Colors.black : null,
      useSystemColors: false,
      fontFamily: AppSettings.systemFont.value ? 'SystemFont' : null,
      fontFamilyFallback: twemoji == true
          ? ['Twemoji Mozilla', 'SystemFont', 'Roboto']
          : null,
      dividerColor: brightness == Brightness.dark
          ? colorScheme.surfaceContainerHighest
          : colorScheme.surfaceContainer,
      popupMenuTheme: PopupMenuThemeData(
        // Zonder expliciete tekstkleur erfde een popupmenu dat vanuit de
        // AppBar wordt geopend de witte toolbar-tekstkleur, terwijl de
        // menu-achtergrond licht (surfaceContainerHigh) blijft. Op licht
        // thema werd het menu daardoor onleesbaar. Altijd onSurface forceren.
        color: colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            color: colorScheme.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          iconColor: colorScheme.onSurface,
          disabledIconColor: colorScheme.onSurface,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: colorScheme.onSurface.withAlpha(128),
        selectionHandleColor: colorScheme.secondary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius),
        ),
        contentPadding: const EdgeInsets.all(12),
      ),
      chipTheme: ChipThemeData(
        showCheckmark: false,
        backgroundColor: colorScheme.surfaceContainer,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius),
        ),
      ),
      appBarTheme: AppBarTheme(
        toolbarHeight: isColumnMode ? 72 : 56,
        backgroundColor: isColumnMode ? colorScheme.surface : headerColor,
        foregroundColor: isColumnMode ? null : onHeaderColor,
        shadowColor: isColumnMode
            ? colorScheme.surfaceContainer.withAlpha(128)
            : null,
        surfaceTintColor: isColumnMode ? colorScheme.surface : null,
        actionsPadding: isColumnMode
            ? const EdgeInsets.symmetric(horizontal: 16.0)
            : null,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: brightness.reversed,
          statusBarBrightness: brightness,
          systemNavigationBarIconBrightness: brightness.reversed,
          systemNavigationBarColor: colorScheme.surface,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: BorderSide(width: 1, color: colorScheme.primary),
          shape: RoundedRectangleBorder(
            side: BorderSide(color: colorScheme.primary),
            borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
          ),
        ),
      ),
      snackBarTheme: isColumnMode
          ? const SnackBarThemeData(
              showCloseIcon: true,
              behavior: SnackBarBehavior.floating,
              width: FluffyThemes.columnWidth * 1.5,
            )
          : const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.secondaryContainer,
          foregroundColor: colorScheme.onSecondaryContainer,
          elevation: 0,
          padding: const EdgeInsets.all(16),
          textStyle: const TextStyle(fontSize: 16),
        ),
      ),
    );
  }
}

extension on Brightness {
  Brightness get reversed =>
      this == Brightness.dark ? Brightness.light : Brightness.dark;
}

extension BubbleColorTheme on ThemeData {
  /// Uitgaande bubbel: de containerkleur van het thema.
  ///
  /// Waarom niet een eigen kleur: het thema garandeert voor het paar
  /// (primaryContainer, onPrimaryContainer) minstens 4.5:1. Met de oude
  /// eigen teal (primary gemengd met surface) haalde de berichttekst in
  /// light mode nog maar 4.29:1 — net onder de AA-norm voor kleine tekst.
  /// De containerkleur is bovendien WhatsApp-achtig: een bleke eigen
  /// bubbel op een neutrale achtergrond.
  Color get bubbleColor => whatsAppBubbleColor;

  /// Tekst op de uitgaande bubbel: het bijbehorende "on"-color van het
  /// thema, dus altijd met de juiste contrastwaarde.
  Color get onBubbleColor => colorScheme.onPrimaryContainer;

  /// WhatsApp-groene eigen bubbel (als de instelling aan staat).
  ///
  /// WhatsApp gebruikt een herkenbaar bleek groen (#D9FDD3) in light mode en
  /// een donker teal-groen (#005C4B) in dark mode. Dit staat los van het
  /// Material-You-thema, want het is een bewuste WhatsApp-keuze.
  Color get whatsAppBubbleColor => brightness == Brightness.light
      ? const Color(0xFFD9FDD3)
      : const Color(0xFF005C4B);

  /// Tekst op de WhatsApp-groene bubbel. Op het bleke groen is donkere tekst
  /// leesbaar; op het donkere teal is lichte tekst nodig.
  Color get whatsAppOnBubbleColor => brightness == Brightness.light
      ? const Color(0xFF111B21)
      : const Color(0xFFE9EDEF);

  /// WhatsApp-groen voor de ongelezen-badge in de chatlijst.
  Color get whatsAppBadgeColor => brightness == Brightness.light
      ? const Color(0xFF25D366)
      : const Color(0xFF00A884);

  /// Inkomende bubbel. Licht thema: één stap boven surface. Donker thema:
  /// hetzelfde vlak, één stap hoger dan de pagina.
  ///
  /// Was hardcoded WhatsApp-grijs (#1E2225); met surfaceContainerHigh
  /// volgt de bubbel het thema én blijft hij neutraal, zodat de eigen
  /// bubbel de kleur draagt.
  Color get incomingBubbleColor => brightness == Brightness.light
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF202C33);

  /// WhatsApp-achtige kop: donkergroen in licht, leigrijs in donker.
  Color get chatHeaderColor => brightness == Brightness.light
      ? const Color(0xFF008069)
      : const Color(0xFF1F2C34);

  /// WhatsApp-style read-receipt blue for the double tick on own messages.
  ///
  /// Helder blauw in dark mode (#53BDEB, zoals WhatsApp) en de donkere
  /// tint van dezelfde blauw in light mode (#1F6FEB). Het lichte ijsblauw
  /// (#B9E7FA) dat hier eerst stond, haalde nog 1.0:1 op de bleke lichte
  /// bubbel en was daarmee onzichtbaar. Beide halen ≥3.0 op hun bubbel,
  /// bewaakt in test/read_receipt_blue_test.dart met de echte themakleuren.
  Color get readReceiptBlue => brightness == Brightness.light
      ? const Color(0xFF1F6FEB)
      : const Color(0xFF53BDEB);

  /// Subtle border for incoming bubbles in light mode so they don't
  /// blend into the background. Dark mode surfaces already have enough
  /// contrast without a border.
  Border? get incomingBubbleBorder => brightness == Brightness.light
      ? Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
          width: 0.5,
        )
      : null;

  /// Reply indicator bar color: opacity-based so it blends with any
  /// bubble background.
  Color replyBarColor(bool ownMessage) => ownMessage
      ? onBubbleColor.withValues(alpha: 0.35)
      : colorScheme.primary.withValues(alpha: 0.3);

  Color get secondaryBubbleColor => HSLColor.fromColor(
    brightness == Brightness.light
        ? colorScheme.tertiary
        : colorScheme.tertiaryContainer,
  ).withSaturation(0.5).toColor();

  /// Achtergrond van de invoerbalk-capsule. Donker: vaste WhatsApp-grijs
  /// (#1E2225); licht: surface.
  Color get inputBarColor => brightness == Brightness.light
      ? colorScheme.surface
      : const Color(0xFF1E2225);

  /// Accentkleur voor de invoerbalk (border-highlight bij tekst). Donker:
  /// WhatsApp-teal (#005C53); licht: primair.
  Color get inputBarAccent => brightness == Brightness.light
      ? colorScheme.primary
      : const Color(0xFF005C53);

  /// Achtergrond van de ronde verstuurknop: WhatsApp-groen (#00A884) met een
  /// wit icoon, zowel voor de microfoon als voor de verstuurpijl.
  Color get sendButtonColor => const Color(0xFF00A884);

  /// Icoonkleur van de verstuurknop: wit op WhatsApp-groen.
  Color get sendButtonIconColor => Colors.white;
}
