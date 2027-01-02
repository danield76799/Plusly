import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/utils/reaction_push_rules.dart';

class _FakeClient extends Fake implements Client {
  _FakeClient({this.rules});

  PushRuleSet? rules;
  final List<String> calls = [];

  @override
  String? get userID => '@me:example.org';

  @override
  PushRuleSet? get globalPushRules => rules;

  @override
  Future<void> setPushRuleEnabled(
    PushRuleKind kind,
    String ruleId,
    bool enabled,
  ) async {
    calls.add('setEnabled:${kind.name}:$ruleId:$enabled');
  }

  @override
  Future<void> setPushRule(
    PushRuleKind kind,
    String ruleId,
    List<Object?> actions, {
    String? before,
    String? after,
    List<PushCondition>? conditions,
    String? pattern,
  }) async {
    calls.add('setRule:${kind.name}:$ruleId:${actions.length}:${conditions?.length ?? 0}');
  }

  @override
  Future<void> deletePushRule(PushRuleKind kind, String ruleId) async {
    calls.add('deleteRule:${kind.name}:$ruleId');
  }
}

class _FakeRoom extends Fake implements Room {
  _FakeRoom({required this.id, required this.client});

  @override
  final String id;

  @override
  final Client client;

  @override
  List<User> getParticipants([List<Membership>? filter]) => const [];

  @override
  User unsafeGetUserFromMemoryOrFallback(String userId) =>
      User(userId, room: this, displayName: 'Me');
}

PushRule _defaultSuppressRule({bool enabled = true}) => PushRule(
      actions: const [],
      default$: true,
      enabled: enabled,
      ruleId: kDefaultReactionSuppressRuleId,
      conditions: [
        PushCondition(
          kind: PushRuleConditions.eventMatch.name,
          key: 'type',
          pattern: EventTypes.Reaction,
        ),
      ],
    );

PushRule _customNotifyRule({bool enabled = true}) => PushRule(
      actions: List<Object?>.from(kReactionNotifyActions),
      default$: false,
      enabled: enabled,
      ruleId: kReactionNotifyRuleId,
      conditions: [
        PushCondition(
          kind: PushRuleConditions.eventMatch.name,
          key: 'type',
          pattern: EventTypes.Reaction,
        ),
      ],
    );

void main() {
  group('isReactionNotificationsEnabled', () {
    test('returns false when pushRules is null', () {
      expect(isReactionNotificationsEnabled(null), isFalse);
    });

    test('returns false for default Matrix ruleset suppressing reactions', () {
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: true)],
        underride: const [],
      );
      expect(isReactionNotificationsEnabled(rules), isFalse);
    });

    test('returns false when suppress rule is disabled but no notify rule exists', () {
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: false)],
        underride: const [],
      );
      expect(isReactionNotificationsEnabled(rules), isFalse);
    });

    test('returns false when suppress rule is still enabled even if notify rule exists', () {
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: true)],
        underride: [_customNotifyRule(enabled: true)],
      );
      expect(isReactionNotificationsEnabled(rules), isFalse);
    });

    test('returns false when custom notify rule is disabled', () {
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: false)],
        underride: [_customNotifyRule(enabled: false)],
      );
      expect(isReactionNotificationsEnabled(rules), isFalse);
    });

    test('returns true when suppress rule is disabled and custom notify rule is enabled', () {
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: false)],
        underride: [_customNotifyRule(enabled: true)],
      );
      expect(isReactionNotificationsEnabled(rules), isTrue);
    });

    test('returns true when suppress rule is absent and custom notify rule is enabled', () {
      final rules = PushRuleSet(
        override: const [],
        underride: [_customNotifyRule(enabled: true)],
      );
      expect(isReactionNotificationsEnabled(rules), isTrue);
    });
  });

  group('setReactionNotificationsEnabled', () {
    test('enabling disables .m.rule.reaction and installs underride notify rule', () async {
      final client = _FakeClient(
        rules: PushRuleSet(
          override: [_defaultSuppressRule(enabled: true)],
          underride: const [],
        ),
      );
      await setReactionNotificationsEnabled(client, true);
      expect(client.calls, [
        'setEnabled:override:.m.rule.reaction:false',
        'setRule:underride:$kReactionNotifyRuleId:2:1',
      ]);
    });

    test('disabling deletes underride notify rule and re-enables .m.rule.reaction', () async {
      final client = _FakeClient(
        rules: PushRuleSet(
          override: [_defaultSuppressRule(enabled: false)],
          underride: [_customNotifyRule(enabled: true)],
        ),
      );
      await setReactionNotificationsEnabled(client, false);
      expect(client.calls, [
        'deleteRule:underride:$kReactionNotifyRuleId',
        'setEnabled:override:.m.rule.reaction:true',
      ]);
    });
  });

  group('PushruleEvaluator integration', () {
    Event buildReactionEvent(String roomId) {
      final client = _FakeClient();
      final room = _FakeRoom(id: roomId, client: client);
      return Event(
        eventId: r'$reaction1',
        room: room,
        senderId: '@other:example.org',
        type: EventTypes.Reaction,
        originServerTs: DateTime(2027, 1, 2),
        content: {
          'm.relates_to': {
            'rel_type': RelationshipTypes.reaction,
            'event_id': r'$msg1',
            'key': '👍',
          },
        },
      );
    }

    test('notifies on m.reaction in unmuted room when enabled', () {
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: false)],
        underride: [_customNotifyRule(enabled: true)],
      );
      final evaluator = PushruleEvaluator.fromRuleset(rules);
      final result = evaluator.match(buildReactionEvent('!room1:example.org'));
      expect(result.notify, isTrue);
      expect(result.sound, 'default');
    });

    test('does not notify when default suppress rule is enabled', () {
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: true)],
        underride: [_customNotifyRule(enabled: true)],
      );
      final evaluator = PushruleEvaluator.fromRuleset(rules);
      final result = evaluator.match(buildReactionEvent('!room1:example.org'));
      expect(result.notify, isFalse);
    });

    test('respects room-level mute (mentionsOnly) even when reaction notifications are enabled', () {
      const mutedRoomId = '!muted:example.org';
      final rules = PushRuleSet(
        override: [_defaultSuppressRule(enabled: false)],
        room: [
          PushRule(
            actions: const [],
            default$: false,
            enabled: true,
            ruleId: mutedRoomId,
          ),
        ],
        underride: [_customNotifyRule(enabled: true)],
      );
      final evaluator = PushruleEvaluator.fromRuleset(rules);
      final result = evaluator.match(buildReactionEvent(mutedRoomId));
      expect(result.notify, isFalse);
    });

    test('respects override room mute (dontNotify) even when reaction notifications are enabled', () {
      const mutedRoomId = '!silent:example.org';
      final rules = PushRuleSet(
        override: [
          PushRule(
            actions: const [],
            default$: false,
            enabled: true,
            ruleId: mutedRoomId,
            conditions: [
              PushCondition(
                kind: PushRuleConditions.eventMatch.name,
                key: 'room_id',
                pattern: mutedRoomId,
              ),
            ],
          ),
          _defaultSuppressRule(enabled: false),
        ],
        underride: [_customNotifyRule(enabled: true)],
      );
      final evaluator = PushruleEvaluator.fromRuleset(rules);
      final result = evaluator.match(buildReactionEvent(mutedRoomId));
      expect(result.notify, isFalse);
    });
  });
}
