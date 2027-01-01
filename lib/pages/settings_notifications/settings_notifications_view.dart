import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

import 'package:app_settings/app_settings.dart' as app_settings;
import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/themes.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/settings_notifications/push_rule_extensions.dart';
import 'package:Pulsly/utils/first_launch_setup.dart';
import 'package:Pulsly/utils/screen_wake_permission.dart';
import 'package:Pulsly/widgets/layouts/max_width_body.dart';
import 'package:Pulsly/widgets/list_divider.dart';
import '../../utils/localized_exception_extension.dart';
import '../../widgets/matrix.dart';
import 'settings_notifications.dart';

class SettingsNotificationsView extends StatelessWidget {
  final SettingsNotificationsController controller;

  const SettingsNotificationsView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !FluffyThemes.isColumnMode(context),
        centerTitle: FluffyThemes.isColumnMode(context),
        title: Text(L10n.of(context).notifications),
      ),
      body: MaxWidthBody(
        child: StreamBuilder(
          stream: Matrix.of(context).client.onSync.stream.where(
            (syncUpdate) =>
                syncUpdate.accountData?.any(
                  (accountData) => accountData.type == 'm.push_rules',
                ) ??
                false,
          ),
          builder: (BuildContext context, _) {
            final theme = Theme.of(context);
            final pushRules = Matrix.of(context).client.globalPushRules;
            final pushCategories = [
              if (pushRules?.override?.isNotEmpty ?? false)
                (rules: pushRules?.override ?? [], kind: PushRuleKind.override),
              if (pushRules?.content?.isNotEmpty ?? false)
                (rules: pushRules?.content ?? [], kind: PushRuleKind.content),
              if (pushRules?.sender?.isNotEmpty ?? false)
                (rules: pushRules?.sender ?? [], kind: PushRuleKind.sender),
              if (pushRules?.underride?.isNotEmpty ?? false)
                (
                  rules: pushRules?.underride ?? [],
                  kind: PushRuleKind.underride,
                ),
            ];
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                children: [
                  if (pushRules != null)
                    Material(
                      borderRadius: borderRadius,
                      clipBehavior: .hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      child: Column(
                        children: [
                          for (final category in pushCategories) ...[
                            ListTile(
                              title: Text(
                                category.kind.localized(L10n.of(context)),
                                style: TextStyle(
                                  color: theme.colorScheme.secondary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            for (final rule in category.rules)
                              ListTile(
                                title: Text(
                                  rule.getPushRuleName(L10n.of(context)),
                                ),
                                subtitle: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: rule.getPushRuleDescription(
                                          L10n.of(context),
                                        ),
                                      ),
                                      const TextSpan(text: ' '),
                                      WidgetSpan(
                                        child: InkWell(
                                          onTap: () => controller.editPushRule(
                                            rule,
                                            category.kind,
                                          ),
                                          child: Text(
                                            L10n.of(context).more,
                                            style: TextStyle(
                                              color: theme.colorScheme.primary,
                                              decoration:
                                                  TextDecoration.underline,
                                              decorationColor:
                                                  theme.colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                trailing: Switch.adaptive(
                                  value: rule.enabled,
                                  onChanged: controller.isLoading
                                      ? null
                                      : (_) => controller.togglePushRule(
                                          category.kind,
                                          rule,
                                        ),
                                ),
                              ),
                            const ListDivider(),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Material(
                    borderRadius: borderRadius,
                    clipBehavior: .hardEdge,
                    color: theme.colorScheme.surfaceContainerHigh,
                    child: Column(
                      children: [
                        ListTile(
                          title: Text(
                            'Push Notificaties',
                            style: TextStyle(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        ListTile(
                          leading: const Icon(Icons.tune),
                          title: Text(L10n.of(context).pushSettingsTitle),
                          subtitle: Text(
                            L10n.of(context).pushSettingsSubtitle,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => showFirstLaunchSetup(context),
                        ),
                        const ListDivider(),
                        ListTile(
                          leading: const Icon(Icons.brightness_5_outlined),
                          title: Text(L10n.of(context).wakeScreenOnNotification),
                          subtitle: FutureBuilder<bool>(
                            future: controller.wakeScreenFuture,
                            builder: (context, snapshot) {
                              final allowed = snapshot.data ?? true;
                              return Text(
                                allowed
                                    ? L10n.of(context).wakeScreenOnNotificationEnabled
                                    : L10n.of(context).wakeScreenOnNotificationDisabled,
                              );
                            },
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => ScreenWakePermission.openSettings(),
                        ),
                        const ListDivider(),
                        ListTile(
                          title: Text(L10n.of(context).registerPushNotifications),
                          subtitle: Text(L10n.of(context).registerPushSubtitle),
                          trailing: ElevatedButton.icon(
                            onPressed: controller.isLoading
                                ? null
                                : () => controller.registerPush(),
                            icon: const Icon(Icons.notifications_active),
                            label: Text(L10n.of(context).enable),
                          ),
                        ),
                        const ListDivider(),
                        ListTile(
                          title: Text(
                            L10n.of(context).devices,
                            style: TextStyle(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        FutureBuilder<List<Pusher>?>(
                          future: controller.pusherFuture ??= Matrix.of(
                            context,
                          ).client.getPushers(),
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return Center(
                                child: Text(
                                  snapshot.error!.toLocalizedString(context),
                                ),
                              );
                            }
                            if (snapshot.connectionState !=
                                ConnectionState.done) {
                              return const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(
                                  child: CircularProgressIndicator.adaptive(
                                    strokeWidth: 2,
                                  ),
                                ),
                              );
                            }
                            final pushers = snapshot.data ?? [];
                            if (pushers.isEmpty) {
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 16.0),
                                  child: Text(
                                    L10n.of(context).noOtherDevicesFound,
                                  ),
                                ),
                              );
                            }
                            return ListView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              shrinkWrap: true,
                              itemCount: pushers.length,
                              itemBuilder: (_, i) => ListTile(
                                title: Text(
                                  '${pushers[i].appDisplayName} - ${pushers[i].appId}',
                                ),
                                subtitle: Text(pushers[i].data.url.toString()),
                                onTap: () => controller.onPusherTap(pushers[i]),
                              ),
                            );
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.bug_report_outlined),
                          title: Text(L10n.of(context).pushDiagnose),
                          subtitle: Text(L10n.of(context).pushDebugSubtitle),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/rooms/settings/push-debug'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.notifications_outlined),
                          title: Text(L10n.of(context).notifications),
                          subtitle: Text(
                            L10n.of(context).generalNotificationSettings,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            try {
                              await app_settings.AppSettings.openAppSettings(
                                type: app_settings.AppSettingsType.notification,
                              );
                            } catch (_) {
                              await app_settings.AppSettings.openAppSettings();
                            }
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.battery_std_outlined),
                          title: Text(L10n.of(context).batteryOptimization),
                          subtitle: Text(L10n.of(context).batteryOptimizationSubtitle),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            try {
                              await app_settings.AppSettings.openAppSettings(
                                type: app_settings.AppSettingsType.batteryOptimization,
                              );
                            } catch (_) {
                              await app_settings.AppSettings.openAppSettings();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
