import 'dart:convert';
import 'dart:io';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

const _examples = '../../../contracts/m-v1/examples';

Map<String, Object?> _example(String path) =>
    jsonDecode(File('$_examples/$path').readAsStringSync()) as Map<String, Object?>;

/// The design's box, at e7:10460.
final _box = Snapshot.fromJson(_example('snapshot/the-design-box.json'));

/// An event of [type] with [data], right after the box's head (or at [seq]).
BoxEvent _event(String type, Map<String, Object?> data, {String? seq}) => BoxEvent.fromJson({
  'v': 1,
  'seq': seq ?? _box.headSeq.next.toString(),
  'ts': '2026-11-30T09:44:00Z',
  'type': type,
  'subject': <String, Object?>{},
  'data': data,
  'origin': {'source': 'box', 'device_id': null, 'client_id': null},
});

Map<String, Object?> _data(String example) => _example('event/$example')['data']! as Map<String, Object?>;

Agent _agent(Snapshot s, String id) => s.agents.singleWhere((a) => a.agentId == id);

void main() {
  test('every event moves the head to its seq', () {
    final after = _box.apply(_event('goal.started', {'goal_id': 'g42'}));
    expect(after.headSeq, _box.headSeq.next);
    expect(after.serverTime, DateTime.utc(2026, 11, 30, 9, 44));
  });

  test('an event at or before the head changes nothing: a replay is harmless', () {
    final event = _event('agent.removed', {'agent_id': 't6'}, seq: 'e7:10460');
    expect(_box.apply(event), _box);
  });

  test('an event of another epoch asks for a reload', () {
    expect(() => _box.apply(_event('goal.started', {'goal_id': 'g42'}, seq: 'e8:1')), throwsA(isA<EpochMismatch>()));
  });

  test('an event type the app does not know only moves the head', () {
    final after = _box.apply(_event('hologram.shown', {'depth': 3}));
    expect(after, _box.copyWith(headSeq: after.headSeq, seq: after.seq, serverTime: after.serverTime));
  });

  group('agents', () {
    test('agent.added puts a tab in tab order', () {
      final added = _agent(_box, 't3').toJson()
        ..['agent_id'] = 't9'
        ..['index'] = 3
        ..['is_active'] = false;
      final after = _box.apply(_event('agent.added', added));
      expect(after.agents.map((a) => a.agentId), ['t1', 't2', 't3', 't9', 't4', 't5', 't6']);
    });

    test('agent.updated replaces the tab, and an active tab becomes the box active one', () {
      final t3 = _agent(_box, 't3').toJson()
        ..['title'] = 'Flutter UX'
        ..['is_active'] = true;
      final after = _box.apply(_event('agent.updated', t3));
      expect(_agent(after, 't3').title, 'Flutter UX');
      expect(after.activeAgentId, 't3');
      expect(after.agents.length, _box.agents.length);
    });

    test('agent.updated of the active tab as not active leaves no active tab', () {
      final after = _box.apply(_event('agent.updated', _data('02-agent.updated.json')));
      expect(after.activeAgentId, isNull);
    });

    test('agent.status changes the state, progress and message', () {
      final after = _box.apply(_event('agent.status', _data('03-agent.status.json')));
      final t1 = _agent(after, 't1');
      expect((t1.state, t1.progress, t1.message), (AgentState.working, 84, 'pytest -q · 120 of 142'));
    });

    test(
      'agent.status of a turn that left a shell running makes it idle with that count, and the next turn clears it',
      () {
        final idle = _box.apply(
          _event('agent.status', {
            ..._data('03-agent.status.json'),
            'state': 'idle',
            'progress': null,
            'message': '1 shell still running',
            'background': 1,
          }),
        );
        expect((_agent(idle, 't1').state, _agent(idle, 't1').background), (AgentState.idle, 1));
        final again = idle.apply(
          _event('agent.status', _data('03-agent.status.json'), seq: idle.headSeq.next.toString()),
        );
        expect(_agent(again, 't1').background, isNull);
      },
    );

    test('agent.removed drops the tab, and the active one if it was', () {
      final after = _box.apply(_event('agent.removed', {'agent_id': 't1'}));
      expect(after.agents.map((a) => a.agentId), isNot(contains('t1')));
      expect(after.activeAgentId, isNull);
    });
  });

  group('the sysop', () {
    test('sysop.state changes its state and keeps its goals', () {
      final after = _box.apply(_event('sysop.state', _data('05-sysop.state.json')));
      expect((after.sysop!.state, after.sysop!.queueLen), (SysopState.working, 1));
      expect(after.sysop!.goals, _box.sysop!.goals);
    });

    test('sysop.state on a box that had no sysop gives it one', () {
      final bare = Snapshot.fromJson(_example('snapshot/a-new-box-without-sysop.json'));
      final event = _event('sysop.state', _data('05-sysop.state.json'), seq: 'e1:1');
      expect(bare.apply(event).sysop!.state, SysopState.working);
    });

    test('goal.created adds a goal at the end, and the conversation keeps the last 15', () {
      var s = _box;
      for (var i = 0; i < 20; i++) {
        final goal = {..._data('06-goal.created.json'), 'goal_id': 'g${100 + i}'};
        s = s.apply(_event('goal.created', goal, seq: 'e7:${10461 + i}'));
      }
      expect(s.sysop!.goals.length, ApplyEvent.maxGoals);
      expect(s.sysop!.goals.last.goalId, 'g119');
      expect(s.sysop!.goals.first.goalId, 'g105');
    });

    test('goal.started runs it; goal.say sets its reply; goal.ended ends it at the event time', () {
      final started = _box.apply(_event('goal.started', {'goal_id': 'g42'}));
      expect(started.sysop!.goals.single.state, GoalState.running);
      final said = started.apply(_event('goal.say', _data('09-goal.say.json'), seq: 'e7:10462'));
      expect(said.sysop!.goals.single.reply, startsWith('The test fails'));
      final ended = said.apply(_event('goal.ended', _data('14-goal.ended.json'), seq: 'e7:10463'));
      final goal = ended.sysop!.goals.single;
      expect(goal.state, GoalState.done);
      expect(goal.reply, startsWith('The build is green'));
      expect(goal.endedAt, DateTime.utc(2026, 11, 30, 9, 44));
    });

    test('a timer run keeps its name and run number, and goal.ended marks it quiet (1.15)', () {
      final created = _box.apply(_event('goal.created', _data('29-goal.created-schedule-run.json'), seq: 'e7:10462'));
      final ended = created.apply(_event('goal.ended', _data('30-goal.ended-quiet-run.json'), seq: 'e7:10463'));
      final run = ended.sysop!.goals.singleWhere((g) => g.goalId == 'g57');
      expect((run.automationName, run.automationRun, run.quiet), ('shop-api build watch', 4, true));
    });

    test('goal.ended of a failed goal keeps its error code (1.16)', () {
      final ended = _box.apply(_event('goal.ended', {..._data('31-goal.ended-lost.json'), 'goal_id': 'g42'}));
      expect(
        (ended.sysop!.goals.single.state, ended.sysop!.goals.single.errorCode),
        (GoalState.failed, GoalErrorCode.lost),
      );
    });

    test('goal.ended of a quota failure keeps when the quota comes back (1.17)', () {
      final ended = _box.apply(_event('goal.ended', {..._data('33-goal.ended-quota-until.json'), 'goal_id': 'g42'}));
      final g = ended.sysop!.goals.single;
      expect((g.errorCode, g.errorUntil), (GoalErrorCode.brainQuota, DateTime.utc(2026, 12, 7, 14)));
    });

    test('goal.step replaces a step where it is, or adds it at the end', () {
      final done = {..._data('08-goal.step.json'), 'state': 'ok', 'label': 'run shop-api · installed'};
      final after = _box.apply(_event('goal.step', done));
      final steps = after.sysop!.goals.single.steps;
      expect(steps.length, 4);
      expect((steps[3].state, steps[3].label), (StepState.ok, 'run shop-api · installed'));
      final added = after.apply(_event('goal.step', {...done, 'step_id': 'g42.5'}, seq: 'e7:10462'));
      expect(added.sysop!.goals.single.steps.map((s) => s.stepId).last, 'g42.5');
    });
  });

  group('what waits for you', () {
    test('approval.pending holds the goal; approval.resolved clears it', () {
      final cleared = _box.apply(_event('approval.resolved', _data('11-approval.resolved.json')));
      expect(cleared.pending.approvals, isEmpty);
      final again = cleared.apply(_event('approval.pending', _data('10-approval.pending.json'), seq: 'e7:10462'));
      expect(again.pending.approvals.single.approvalId, 'ap_9');
      expect(again.sysop!.goals.single.state, GoalState.waiting);
    });

    test('a second approval.pending of the same id replaces it', () {
      final changed = {..._data('10-approval.pending.json'), 'text': 'sudo apt-get install -y libpq5'};
      final after = _box.apply(_event('approval.pending', changed));
      expect(after.pending.approvals.single.text, 'sudo apt-get install -y libpq5');
    });

    test('question.pending adds a question; question.resolved removes it', () {
      final asked = _box.apply(_event('question.pending', _data('12-question.pending.json')));
      expect(asked.pending.questions.single.questionId, 'q3');
      final answered = asked.apply(_event('question.resolved', _data('13-question.resolved.json'), seq: 'e7:10462'));
      expect(answered.pending.questions, isEmpty);
    });
  });

  group('the folders, worktrees and parked sessions (1.1)', () {
    test('folder.updated replaces a folder where it is; a new one goes at the end; folder.removed drops it', () {
      final after = _box.apply(_event('folder.updated', _data('16-folder.updated.json')));
      expect(after.folders.map((f) => f.folderId), _box.folders.map((f) => f.folderId));
      expect(after.folders.first.ahead, 3);
      final fresh = _box.folders.first.toJson()..['folder_id'] = 'f_00000000000000aa';
      final added = after.apply(_event('folder.updated', fresh, seq: after.headSeq.next.toString()));
      expect(added.folders.last.folderId, 'f_00000000000000aa');
      final removed = added.apply(
        _event('folder.removed', {'folder_id': 'f_00000000000000aa'}, seq: added.headSeq.next.toString()),
      );
      expect(removed.folders.map((f) => f.folderId), _box.folders.map((f) => f.folderId));
    });

    test('worktree.updated replaces a worktree; worktree.removed drops it', () {
      final after = _box.apply(_event('worktree.updated', _data('18-worktree.updated.json')));
      expect(after.worktrees.single.ahead, 3);
      final removed = after.apply(
        _event('worktree.removed', _data('19-worktree.removed.json'), seq: after.headSeq.next.toString()),
      );
      expect(removed.worktrees, isEmpty);
    });

    test('parked.updated replaces a parked session; parked.removed drops it', () {
      final after = _box.apply(_event('parked.updated', _data('20-parked.updated.json')));
      expect(after.parked.single.resume, ResumeMode.fresh);
      final removed = after.apply(
        _event('parked.removed', _data('21-parked.removed.json'), seq: after.headSeq.next.toString()),
      );
      expect(removed.parked, isEmpty);
    });
  });

  group('dialogs and stalled state (1.6)', () {
    test('agent.dialog.opened attaches the dialog and blocks the agent; agent.dialog.resolved clears it', () {
      final opened = _box.apply(_event('agent.dialog.opened', _data('22-agent.dialog.opened.json')));
      final t2 = opened.agents.firstWhere((a) => a.agentId == 't2');
      expect(t2.state, AgentState.blocked);
      expect(t2.dialog?.dialogId, 'dlg_t2_1733071200_a1b2');
      expect(t2.dialog?.options.map((o) => o.id), ['allow_once', 'allow_session', 'deny']);

      final resolved = opened.apply(
        _event('agent.dialog.resolved', _data('23-agent.dialog.resolved.json'), seq: opened.headSeq.next.toString()),
      );
      final t2After = resolved.agents.firstWhere((a) => a.agentId == 't2');
      expect(t2After.dialog, isNull);
    });

    test('agent.stalled marks the agent as stalled', () {
      final stalled = _box.apply(_event('agent.stalled', _data('24-agent.stalled.json')));
      final t1 = stalled.agents.firstWhere((a) => a.agentId == 't1');
      expect(t1.state, AgentState.stalled);
    });
  });
}
