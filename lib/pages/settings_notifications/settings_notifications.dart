import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:matrix/matrix.dart';
import 'package:unifiedpush/unifiedpush.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/settings_notifications/push_rule_extensions.dart';
import 'package:Pulsly/utils/localized_exception_extension.dart';
import 'package:Pulsly/utils/reaction_push_rules.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import '../../widgets/matrix.dart';
import 'settings_notifications_view.dart';

class SettingsNotifications extends StatefulWidget {
  const SettingsNotifications({super.key});

  @override
  SettingsNotificationsController createState() =>
      SettingsNotificationsController();
}

class SettingsNotificationsController extends State<SettingsNotifications> {
  bool isLoading = false;

  void onPusherTap(Pusher pusher) async {
    final delete = await showModalActionPopup<bool>(
      context: context,
      title: pusher.deviceDisplayName,
      message: '${pusher.appDisplayName} (${pusher.appId})',
      cancelLabel: L10n.of(context).cancel,
      actions: [
        AdaptiveModalAction(
          label: L10n.of(context).delete,
          isDestructive: true,
          value: true,
        ),
      ],
    );
    if (delete != true) return;

    final success = await showFutureLoadingDialog(
      context: context,
      future: () => Matrix.of(context).client.deletePusher(
        PusherId(appId: pusher.appId, pushkey: pusher.pushkey),
      ),
    );

    if (success.error != null) return;

    setState(() {
      pusherFuture = null;
    });
  }

  Future<List<Pusher>?>? pusherFuture;

  void togglePushRule(PushRuleKind kind, PushRule pushRule) async {
    setState(() {
      isLoading = true;
    });
    try {
      final updateFromSync = Matrix.of(context).client.onSync.stream
          .where(
            (syncUpdate) =>
                syncUpdate.accountData?.any(
                  (accountData) => accountData.type == 'm.push_rules',
                ) ??
                false,
          )
          .first;
      await Matrix.of(
        context,
      ).client.setPushRuleEnabled(kind, pushRule.ruleId, !pushRule.enabled);
      await updateFromSync;
    } catch (e, s) {
      Logs().w('Unable to toggle push rule', e, s);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> toggleReactionNotifications(bool enabled) async {
    setState(() {
      isLoading = true;
    });
    try {
      final client = Matrix.of(context).client;
      final updateFromSync = client.onSync.stream
          .where(
            (syncUpdate) =>
                syncUpdate.accountData?.any(
                  (accountData) => accountData.type == 'm.push_rules',
                ) ??
                false,
          )
          .first
          .timeout(
            const Duration(seconds: 5),
            onTimeout: () => SyncUpdate(nextBatch: ''),
          );
      await setReactionNotificationsEnabled(client, enabled);
      await updateFromSync;
    } catch (e, s) {
      Logs().w('Unable to toggle reaction notifications', e, s);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  void registerPush() async {
    setState(() {
      isLoading = true;
    });
    try {
      Logs().i('[Push] Manual push registration requested');
      final backgroundPush = Matrix.of(context).backgroundPush;
      if (backgroundPush != null) {
        // Reset all flags to force fresh registration
        backgroundPush.upAction = false;
        
        // Ontkoppel de huidige registratie echt. De oude aanpak schreef
        // 'unifiedpush distributor' in de Matrix-store, maar de
        // UnifiedPush-plugin bewaart de gekozen distributeur in zijn eigen
        // opslag (via de connector). Die sleutel deed dus niets, waardoor
        // getDistributor() de oude distributeur bleef teruggeven en het
        // keuzemenu nooit verscheen.
        //
        // unregister(instance) alleen is óók niet genoeg: zolang er oude
        // wees-instanties in de connector-opslag staan (de clientName-
        // instanties van vóór de `default`-fix), wist het de distributeur
        // niet. Daarom via een native brug removeDistributor() aanroepen,
        // die álle instanties én de opgeslagen distributeur verwijdert.
        const channel = MethodChannel('com.danield.plusly.app/unifiedpush');
        final removed = await channel
            .invokeMethod<bool>('removeDistributor')
            .then((v) => v ?? false)
            .catchError((_) => false);
        if (!removed) {
          // Fallback als de native brug er (nog) niet is: verwijder op z'n
          // minst de default-instantie.
          await UnifiedPush.unregister('default');
        }

        // Now setup push - this will show distributor picker
        await backgroundPush.setupPush(
          Matrix.of(context).widget.clients,
        );
      }
      
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L10n.of(context).pushNotificationsRegistered),
        ),
      );
      // Refresh pusher list
      setState(() {
        pusherFuture = null;
      });
    } catch (e, s) {
      Logs().e('[Push] Manual registration failed', e, s);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L10n.of(context).pushRegistrationFailed(e.toLocalizedString(context))),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  void editPushRule(PushRule rule, PushRuleKind kind) async {
    final action = await showAdaptiveDialog<PushRuleDialogAction>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 256),
          child: AlertDialog.adaptive(
            title: Text(rule.getPushRuleName(L10n.of(context))),
            content: Padding(
              padding: const EdgeInsets.only(top: 16.0),
              child: Material(
                borderRadius: BorderRadius.circular(AppConfig.borderRadius),
                color: theme.colorScheme.surfaceContainer,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  scrollDirection: Axis.horizontal,
                  child: SelectableText(
                    prettyJson(rule.toJson()),
                    style: TextStyle(color: theme.colorScheme.onSurface),
                  ),
                ),
              ),
            ),
            actions: [
              AdaptiveDialogAction(
                onPressed: Navigator.of(context).pop,
                child: Text(L10n.of(context).close),
              ),
              if (!rule.ruleId.startsWith('.m.'))
                AdaptiveDialogAction(
                  onPressed: () =>
                      Navigator.of(context).pop(PushRuleDialogAction.delete),
                  child: Text(
                    L10n.of(context).delete,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (action == null) return;
    if (!mounted) return;
    switch (action) {
      case PushRuleDialogAction.delete:
        final consent = await showOkCancelAlertDialog(
          context: context,
          title: L10n.of(context).areYouSure,
          message: L10n.of(context).deletePushRuleCanNotBeUndone,
          okLabel: L10n.of(context).delete,
          isDestructive: true,
        );
        if (consent != OkCancelResult.ok) return;
        if (!mounted) return;
        setState(() {
          isLoading = true;
        });
        try {
          final updateFromSync = Matrix.of(context).client.onSync.stream
              .where(
                (syncUpdate) =>
                    syncUpdate.accountData?.any(
                      (accountData) => accountData.type == 'm.push_rules',
                    ) ??
                    false,
              )
              .first;
          await Matrix.of(context).client.deletePushRule(kind, rule.ruleId);
          await updateFromSync;
        } catch (e, s) {
          Logs().w('Unable to delete push rule', e, s);
          if (!mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
        } finally {
          if (mounted) {
            setState(() {
              isLoading = false;
            });
          }
        }
        return;
    }
  }

  @override
  Widget build(BuildContext context) => SettingsNotificationsView(this);
}

enum PushRuleDialogAction { delete }

String prettyJson(Map<String, Object?> json) {
  const decoder = JsonDecoder();
  const encoder = JsonEncoder.withIndent('    ');
  final object = decoder.convert(jsonEncode(json));
  return encoder.convert(object);
}
