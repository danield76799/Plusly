import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';

/// Custom Matrix underride push rule ID used by Plusly to notify on emoji
/// reactions (`m.reaction`) in both encrypted and unencrypted rooms while
/// still respecting per-room mutes (`override`/`room` rules) and global mute.
const String kReactionNotifyRuleId = 'com.danield.plusly.rule.reaction';

/// Built-in Matrix override push rule that suppresses notifications for
/// `m.reaction` events by default.
const String kDefaultReactionSuppressRuleId = '.m.rule.reaction';

/// Default Matrix push actions for reaction notifications.
const List<Object> kReactionNotifyActions = <Object>[
  'notify',
  <String, Object>{'set_tweak': 'sound', 'value': 'default'},
];

bool _hasNotifyAction(List<Object?> actions) =>
    actions.any((action) => action == 'notify');

/// Returns true when reaction notifications are actively enabled:
/// - the default `.m.rule.reaction` suppress rule is NOT actively blocking
///   reactions, AND
/// - Plusly's `com.danield.plusly.rule.reaction` underride rule is present,
///   enabled, and has a `notify` action.
bool isReactionNotificationsEnabled(PushRuleSet? pushRules) {
  if (pushRules == null) return false;

  final suppressRule = pushRules.override?.firstWhereOrNull(
    (rule) => rule.ruleId == kDefaultReactionSuppressRuleId,
  );
  if (suppressRule != null &&
      suppressRule.enabled &&
      !_hasNotifyAction(suppressRule.actions)) {
    return false;
  }

  final notifyRule = pushRules.underride?.firstWhereOrNull(
    (rule) => rule.ruleId == kReactionNotifyRuleId,
  );
  return notifyRule != null &&
      notifyRule.enabled &&
      _hasNotifyAction(notifyRule.actions);
}

/// Enables or disables notifications for emoji reactions (`m.reaction`) on
/// the homeserver.
///
/// Enabling disables `.m.rule.reaction` (override) and installs an underride
/// rule for `m.reaction` with `notify` + default sound so unencrypted bridge
/// rooms (like WhatsApp) also trigger notifications while muted rooms remain
/// muted. Disabling removes the custom underride rule and re-enables
/// `.m.rule.reaction`.
Future<void> setReactionNotificationsEnabled(
  Client client,
  bool enabled,
) async {
  final pushRules = client.globalPushRules;
  final suppressRule = pushRules?.override?.firstWhereOrNull(
    (rule) => rule.ruleId == kDefaultReactionSuppressRuleId,
  );
  final existingNotifyRule = pushRules?.underride?.firstWhereOrNull(
    (rule) => rule.ruleId == kReactionNotifyRuleId,
  );

  if (enabled) {
    if (suppressRule != null && suppressRule.enabled) {
      await client.setPushRuleEnabled(
        PushRuleKind.override,
        kDefaultReactionSuppressRuleId,
        false,
      );
    }

    await client.setPushRule(
      PushRuleKind.underride,
      kReactionNotifyRuleId,
      kReactionNotifyActions,
      conditions: [
        PushCondition(
          kind: PushRuleConditions.eventMatch.name,
          key: 'type',
          pattern: EventTypes.Reaction,
        ),
      ],
    );

    if (existingNotifyRule != null && !existingNotifyRule.enabled) {
      await client.setPushRuleEnabled(
        PushRuleKind.underride,
        kReactionNotifyRuleId,
        true,
      );
    }
  } else {
    if (existingNotifyRule != null) {
      await client.deletePushRule(
        PushRuleKind.underride,
        kReactionNotifyRuleId,
      );
    }

    if (suppressRule != null && !suppressRule.enabled) {
      await client.setPushRuleEnabled(
        PushRuleKind.override,
        kDefaultReactionSuppressRuleId,
        true,
      );
    }
  }
}
