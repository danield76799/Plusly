import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/chat/events/state_message.dart';
import 'package:Pulsly/utils/color_value.dart';
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/widgets/avatar.dart';
import 'package:Pulsly/widgets/chat_background.dart';
import 'package:Pulsly/widgets/layouts/max_width_body.dart';
import 'package:Pulsly/widgets/list_divider.dart';
import 'package:Pulsly/widgets/matrix.dart';
import 'package:Pulsly/widgets/theme_builder.dart';
import '../../config/app_config.dart';
import '../../widgets/settings_switch_list_tile.dart';
import 'settings_style.dart';

class SettingsStyleView extends StatelessWidget {
  final SettingsStyleController controller;

  const SettingsStyleView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);

    const colorPickerSize = 32.0;
    final client = Matrix.of(context).client;

    final paletteNames = {
      DynamicSchemeVariant.tonalSpot: L10n.of(context).palette_tonalSpot,
      DynamicSchemeVariant.fidelity: L10n.of(context).palette_fidelity,
      DynamicSchemeVariant.monochrome: L10n.of(context).palette_monochrome,
      DynamicSchemeVariant.neutral: L10n.of(context).palette_neutral,
      DynamicSchemeVariant.vibrant: L10n.of(context).palette_vibrant,
      DynamicSchemeVariant.expressive: L10n.of(context).palette_expressive,
      DynamicSchemeVariant.content: L10n.of(context).palette_content,
      DynamicSchemeVariant.rainbow: L10n.of(context).palette_rainbow,
      DynamicSchemeVariant.fruitSalad: L10n.of(context).palette_fruitSalad,
    };

    final hasWallpaper = controller.wallpaperPath != null;
    final previewBackground = (!hasWallpaper &&
            controller.chatBackground != 'none')
        ? controller.chatBackground
        : null;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !FluffyThemes.isColumnMode(context),
        centerTitle: FluffyThemes.isColumnMode(context),
        title: Text(L10n.of(context).changeTheme),
      ),
      backgroundColor: theme.colorScheme.surface,
      body: MaxWidthBody(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: theme.colorScheme.surfaceContainerHigh,
                clipBehavior: Clip.hardEdge,
                borderRadius: borderRadius,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: SegmentedButton<ThemeMode>(
                        selected: {controller.currentTheme},
                        onSelectionChanged: (selected) =>
                            controller.switchTheme(selected.single),
                        segments: [
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text(L10n.of(context).lightTheme),
                            icon: const Icon(Icons.light_mode_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text(L10n.of(context).darkTheme),
                            icon: const Icon(Icons.dark_mode_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text(L10n.of(context).systemTheme),
                            icon: const Icon(Icons.auto_mode_outlined),
                          ),
                        ],
                      ),
                    ),
                    if (controller.currentTheme != ThemeMode.light) ...[
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).pureBlackToggle,
                        onChanged: (b) =>
                            ThemeController.of(context).setPureBlack(b),
                        setting: AppSettings.pureBlack,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: theme.colorScheme.surfaceContainerHigh,
                clipBehavior: Clip.hardEdge,
                borderRadius: borderRadius,
                child: Column(
                  children: [
                    ListTile(
                      title: Text(
                        L10n.of(context).setColorTheme,
                        style: TextStyle(
                          color: theme.colorScheme.secondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    DynamicColorBuilder(
                      builder: (light, dark) {
                        final systemColor =
                            Theme.of(context).brightness == Brightness.light
                            ? light?.primary
                            : dark?.primary;
                        final colors = [
                          null,
                          AppConfig.chatColor,
                          ...Colors.primaries,
                        ];
                        if (systemColor == null) {
                          colors.remove(null);
                        }
                        return GridView.builder(
                          shrinkWrap: true,
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 64,
                              ),
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: colors.length,
                          itemBuilder: (context, i) {
                            final color = colors[i];
                            return Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Tooltip(
                                message: color == null
                                    ? L10n.of(context).systemTheme
                                    : '#${color.hexValue.toRadixString(16).toUpperCase()}',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    colorPickerSize,
                                  ),
                                  onTap: () => controller.setChatColor(color),
                                  child: Material(
                                    color: color ?? systemColor,
                                    elevation: 6,
                                    borderRadius: BorderRadius.circular(
                                      colorPickerSize,
                                    ),
                                    child: SizedBox(
                                      width: colorPickerSize,
                                      height: colorPickerSize,
                                      child: controller.currentColor == color
                                          ? Center(
                                              child: Icon(
                                                Icons.check,
                                                size: 16,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onPrimary,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    const ListDivider(),
                    ListTile(
                      leading: const Icon(Icons.colorize),
                      title: Text(L10n.of(context).customColor),
                      subtitle: Text(L10n.of(context).customColorDescription),
                      onTap: () => controller.openCustomColorPicker(),
                    ),
                    const ListDivider(),
                    ListTile(
                      subtitle: Text(
                        paletteNames[ThemeController.of(context).variant]!,
                      ),
                      title: Text(L10n.of(context).colorPalette),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: controller.setSchemeVariant,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: theme.colorScheme.surfaceContainerHigh,
                clipBehavior: Clip.hardEdge,
                borderRadius: borderRadius,
                child: Column(
                  children: [
                    ListTile(
                      title: Text(
                        L10n.of(context).messagesStyle,
                        style: TextStyle(
                          color: theme.colorScheme.secondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    // Bericht-layout keuze (Extera Next): Plusly-bubbels /
                    // Klassieke bubbels / Modern
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: StatefulBuilder(
                        builder: (context, setButtonState) => SegmentedButton<String>(
                          selected: {
                            switch (AppSettings.messageStyle.value) {
                              'bubbles_legacy' => 'bubbles_legacy',
                              'modern' => 'modern',
                              _ => 'bubbles',
                            },
                          },
                          onSelectionChanged: (selection) async {
                            await AppSettings.messageStyle.setItem(
                              selection.first,
                            );
                            setButtonState(() {});
                          },
                          segments: const [
                            ButtonSegment(
                              value: 'bubbles',
                              label: Text('Bubbles'),
                            ),
                            ButtonSegment(
                              value: 'bubbles_legacy',
                              label: Text('Klassiek'),
                            ),
                            ButtonSegment(
                              value: 'modern',
                              label: Text('Modern'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const ListDivider(),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).whatsAppGreenBubble,
                      subtitle: L10n.of(context).whatsAppGreenBubbleDescription,
                      setting: AppSettings.whatsAppGreenOwnBubble,
                    ),
                    const ListDivider(),
                    ListTile(
                      title: Text(L10n.of(context).bubbleCornerRadius),
                      trailing: Text(
                        AppSettings.bubbleCornerRadius.value
                            .clamp(0.0, 20.0)
                            .toStringAsFixed(0),
                      ),
                    ),
                    Slider.adaptive(
                      min: 0,
                      max: 20,
                      divisions: 20,
                      value: AppSettings.bubbleCornerRadius.value.clamp(
                        0.0,
                        20.0,
                      ),
                      semanticFormatterCallback: (d) => d.toStringAsFixed(0),
                      onChanged: controller.changeBubbleCornerRadius,
                    ),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).showBubbleTail,
                      subtitle: L10n.of(context).showBubbleTailDescription,
                      setting: AppSettings.showBubbleTail,
                    ),
                    const ListDivider(),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).showReadReceiptAvatars,
                      setting: AppSettings.showReadReceiptAvatars,
                    ),
                    const SizedBox(height: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: FluffyThemes.animationDuration,
                          curve: FluffyThemes.animationCurve,
                          decoration: const BoxDecoration(),
                          clipBehavior: Clip.hardEdge,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (previewBackground != null)
                                Positioned.fill(
                                  child: ChatBackground(background: previewBackground),
                                ),
                              if (hasWallpaper)
                                Positioned.fill(
                                  child: ClipRect(
                                    child: Opacity(
                                      opacity: controller.wallpaperOpacity,
                                      child: ImageFiltered(
                                        imageFilter: ImageFilter.blur(
                                          sigmaX: controller.wallpaperBlur,
                                          sigmaY: controller.wallpaperBlur,
                                        ),
                                        child: Image.file(
                                          File(controller.wallpaperPath!),
                                          fit: BoxFit.cover,
                                          width: FluffyThemes.columnWidth * 2,
                                          height: 212,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(height: 16),
                                  Material(
                                    color: hasWallpaper
                                        ? Colors.transparent
                                        : theme.scaffoldBackgroundColor,
                                    child: Column(
                                      children: [
                                        StateMessage(
                                          Event(
                                            eventId: 'style_dummy',
                                            room: Room(
                                              id: '!style_dummy',
                                              client: client,
                                            ),
                                            content: {'membership': 'join'},
                                            type: EventTypes.RoomMember,
                                            senderId: client.userID!,
                                            originServerTs: DateTime.now(),
                                            stateKey: client.userID!,
                                          ),
                                          selected: false,
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: Padding(
                                            padding: EdgeInsets.only(
                                              left:
                                                  12 + 12 + Avatar.defaultSize,
                                              right: 12,
                                              top: hasWallpaper ? 12 : 0,
                                              bottom: 12,
                                            ),
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: theme.bubbleColor,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppConfig.borderRadius,
                                                    ),
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 8,
                                                    ),
                                                child: Text(
                                                  L10n.of(
                                                    context,
                                                  ).settingsStyleMessage1,
                                                  style: TextStyle(
                                                    color: theme.onBubbleColor,
                                                    fontSize:
                                                        AppSettings
                                                            .messageFontSize
                                                            .value *
                                                        AppSettings
                                                            .fontSizeFactor
                                                            .value,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.start,
                                          children: [
                                            const Avatar(name: "K"),
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: Padding(
                                                padding: EdgeInsets.only(
                                                  right: 12,
                                                  left: 12,
                                                  top: hasWallpaper ? 12 : 0,
                                                  bottom: 12,
                                                ),
                                                child: Column(
                                                  children: [
                                                    Material(
                                                      color: theme
                                                          .colorScheme
                                                          .surfaceContainerHigh,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            AppConfig
                                                                .borderRadius,
                                                          ),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 16,
                                                              vertical: 8,
                                                            ),
                                                        child: Text(
                                                          L10n.of(
                                                            context,
                                                          ).settingsStyleMessage2,
                                                          style: TextStyle(
                                                            color: theme
                                                                .colorScheme
                                                                .onSurface,
                                                            fontSize:
                                                                AppSettings
                                                                    .messageFontSize
                                                                    .value *
                                                                AppSettings
                                                                    .fontSizeFactor
                                                                    .value,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: Padding(
                                            padding: EdgeInsets.only(
                                              left:
                                                  12 + 12 + Avatar.defaultSize,
                                              right: 12,
                                              top: hasWallpaper ? 12 : 0,
                                              bottom: 12,
                                            ),
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: theme.bubbleColor,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppConfig.borderRadius,
                                                    ),
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 8,
                                                    ),
                                                child: Text(
                                                  L10n.of(
                                                    context,
                                                  ).settingsStyleMessage3,
                                                  style: TextStyle(
                                                    color: theme.onBubbleColor,
                                                    fontSize:
                                                        AppSettings
                                                            .messageFontSize
                                                            .value *
                                                        AppSettings
                                                            .fontSizeFactor
                                                            .value,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        SettingsSwitchListTile.adaptive(
                          title: L10n.of(context).enableGradient,
                          setting: AppSettings.enableGradient,
                        ),
                        const ListDivider(),
                        SettingsSwitchListTile.adaptive(
                          title: L10n.of(context).showSeconds,
                          setting: AppSettings.showSeconds,
                        ),
                        const ListDivider(),
                        SettingsSwitchListTile.adaptive(
                          title: L10n.of(context).enableChatFrostedGlass,
                          setting: AppSettings.enableChatFrostedGlass,
                        ),
                        if (!PlatformInfos.isMobile ||
                            AppSettings.twemojiFont.value) ...[
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).useTwemoji,
                            setting: AppSettings.twemojiFont,
                          ),
                        ],
                        const SizedBox(height: 8),
                        _ChatBackgroundPicker(controller: controller),
                        const SizedBox(height: 8),
                        ListTile(
                          title: TextButton.icon(
                            style: TextButton.styleFrom(
                              backgroundColor:
                                  theme.colorScheme.secondaryContainer,
                              foregroundColor:
                                  theme.colorScheme.onSecondaryContainer,
                            ),
                            onPressed: controller.setWallpaper,
                            icon: const Icon(Icons.edit_outlined),
                            label: Text(L10n.of(context).setWallpaper),
                          ),
                          trailing: !hasWallpaper
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.delete_outlined),
                                  color: theme.colorScheme.error,
                                  onPressed: controller.deleteChatWallpaper,
                                ),
                        ),
                        if (hasWallpaper) ...[
                          ListTile(title: Text(L10n.of(context).opacity)),
                          Slider.adaptive(
                            min: 0.1,
                            max: 1.0,
                            divisions: 9,
                            semanticFormatterCallback: (d) => d.toString(),
                            value: controller.wallpaperOpacity,
                            onChanged: controller.updateWallpaperOpacity,
                            onChangeEnd: controller.saveWallpaperOpacity,
                          ),
                          ListTile(title: Text(L10n.of(context).blur)),
                          Slider.adaptive(
                            min: 0.0,
                            max: 10.0,
                            divisions: 10,
                            semanticFormatterCallback: (d) => d.toString(),
                            value: controller.wallpaperBlur,
                            onChanged: controller.updateWallpaperBlur,
                            onChangeEnd: controller.saveWallpaperBlur,
                          ),
                        ],
                        const SizedBox(height: 8),
                      ],
                    ),
                    const ListDivider(),
                    ListTile(
                      title: Text(L10n.of(context).fontSize),
                      trailing: Text(
                        '× ${AppSettings.fontSizeFactor.value.toStringAsFixed(2)}',
                      ),
                    ),
                    Slider.adaptive(
                      min: 0.5,
                      max: 2.5,
                      divisions: 20,
                      value: AppSettings.fontSizeFactor.value,
                      semanticFormatterCallback: (d) => d.toString(),
                      onChanged: controller.changeFontSizeFactor,
                    ),
                    const ListDivider(),
                    ListTile(
                      title: Text(L10n.of(context).avatarBorderRadius),
                      trailing: Text(
                        '× ${AppSettings.avatarBorderRadius.value}',
                      ),
                    ),
                    Slider.adaptive(
                      min: 0.5,
                      max: 1,
                      divisions: 20,
                      value: AppSettings.avatarBorderRadius.value,
                      semanticFormatterCallback: (d) => d.toString(),
                      onChanged: controller.changeAvatarBorderRadius,
                    ),
                    const ListDivider(),
                    ListTile(
                      title: Text(L10n.of(context).stickerScale),
                      trailing: Text('× ${AppSettings.stickerScale.value}'),
                    ),
                    Slider.adaptive(
                      min: 1,
                      max: 5,
                      divisions: 20,
                      value: AppSettings.stickerScale.value,
                      semanticFormatterCallback: (d) => d.toString(),
                      onChanged: controller.changeStickerScale,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: theme.colorScheme.surfaceContainerHigh,
                clipBehavior: Clip.hardEdge,
                borderRadius: borderRadius,
                child: Column(
                  children: [
                    ListTile(
                      title: Text(
                        L10n.of(context).overview,
                        style: TextStyle(
                          color: theme.colorScheme.secondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).presencesToggle,
                      setting: AppSettings.showPresences,
                    ),
                    const ListDivider(),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).separateChatTypes,
                      setting: AppSettings.separateChatTypes,
                    ),
                    const ListDivider(),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).showBridgeFilter,
                      subtitle: L10n.of(context).showBridgeFilterDescription,
                      setting: AppSettings.showBridgeFilter,
                    ),
                    const ListDivider(),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).showSpaceRoomsInGlobalList,
                      setting: AppSettings.showSpaceRoomsInGlobalList,
                    ),
                    if (PlatformInfos.isMobile) ...[
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).displayNavigationRail,
                        setting: AppSettings.displayNavigationRail,
                      ),
                    ],
                    if (PlatformInfos.isAndroid) ...[
                      const ListDivider(),
                      SettingsSwitchListTile.adaptive(
                        title: L10n.of(context).systemFont,
                        setting: AppSettings.systemFont,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}


/// Kiezer voor ingebouwde chatachtergronden + "eigen foto".
class _ChatBackgroundPicker extends StatelessWidget {
  final SettingsStyleController controller;

  const _ChatBackgroundPicker({required this.controller});

  static const _backgrounds = <MapEntry<String, String>>[
    MapEntry('none', 'Geen'),
    MapEntry('whatsapp', 'WhatsApp'),
    MapEntry('dusk', 'Schemering'),
    MapEntry('forest', 'Bos'),
    MapEntry('ocean', 'Oceaan'),
    MapEntry('dots', 'Stippen'),
    MapEntry('waves', 'Golven'),
    MapEntry('stars', 'Sterren'),
    MapEntry('lattice', 'Ruitjes'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Icon(Icons.wallpaper_outlined,
                  size: 18, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(
                'Chatachtergrond',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 116,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final entry in _backgrounds)
                _BackgroundTile(
                  id: entry.key,
                  label: entry.value,
                  selected: controller.chatBackground == entry.key &&
                      controller.wallpaperPath == null,
                  onTap: () => controller.setChatBackground(entry.key),
                ),
              _CustomPhotoTile(controller: controller),
            ],
          ),
        ),
      ],
    );
  }
}

class _BackgroundTile extends StatelessWidget {
  final String id;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BackgroundTile({
    required this.id,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 64,
                height: 84,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    width: selected ? 2.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: id == 'none'
                    ? ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Center(
                          child: Icon(
                            Icons.block,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ChatBackground(background: id),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomPhotoTile extends StatelessWidget {
  final SettingsStyleController controller;

  const _CustomPhotoTile({required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = controller.wallpaperPath != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: controller.setWallpaper,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 64,
                height: 84,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    width: selected ? 2.5 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Eigen foto',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
