import 'dart:convert';
import 'dart:io';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

final _now = DateTime.utc(2026, 11, 30, 12);

/// A Studio snapshot shaped as a real one (base-36 addresses, the labels, the sysop's files), with made-up values.
Snapshot _read([Map<String, Object?> Function(Map<String, Object?>)? change]) {
  final json = jsonDecode(File('test/fixtures/studio_snapshot.json').readAsStringSync()) as Map<String, Object?>;
  return studioSnapshot(change == null ? json : change(json), counter: 7, now: _now);
}

Agent _agent(Snapshot s, String id) => s.agents.singleWhere((a) => a.agentId == id);

void main() {
  test('what it reads is valid against the contract', () {
    expect(contractErrors('snapshot', _read().toJson()), isEmpty);
  });

  test('each state is the next seq of the studio epoch, at the phone\'s time', () {
    final s = _read();
    expect((s.epoch, s.headSeq, s.serverTime), ('studio', const Seq('studio', 7), _now));
  });

  group('tabs', () {
    test('keep their base-36 address and tab order, and the box\'s active tab', () {
      final s = _read();
      expect(s.agents.map((a) => (a.agentId, a.index)), [('t1k', 1), ('t1m', 2), ('t1n', 3), ('t1p', 4)]);
      expect((s.activeAgentId, _agent(s, 't1k').isActive), ('t1k', true));
    });

    test('take the swarmbox.title label, else the terminal title', () {
      final s = _read();
      expect(_agent(s, 't1k').title, 'Auth Retry Fix');
      expect(_agent(s, 't1m').title, 'agy');
    });

    test('are the agent their status, foreground or label says, and a bare shell is a shell', () {
      final s = _read();
      expect(_agent(s, 't1k').kind, AgentKind.claude, reason: 'status.app claude-code');
      expect(_agent(s, 't1m').kind, AgentKind.agy, reason: 'status.app antigravity');
      expect(_agent(s, 't1n').kind, AgentKind.shell, reason: 'a claude label on a bare bash is a shell');
      expect(_agent(s, 't1p').kind, AgentKind.shell, reason: 'podman in a shell');
    });

    test('carry the OSC 7501 state, progress and message; no status is idle; blocked says why', () {
      final s = _read();
      final t1k = _agent(s, 't1k');
      expect((t1k.state, t1k.progress, t1k.message), (AgentState.working, 83, 'pytest -q · 118 of 142'));
      expect((_agent(s, 't1m').state, _agent(s, 't1m').blockedKind), (AgentState.blocked, 'permission'));
      expect(_agent(s, 't1n').state, AgentState.idle);
    });

    test('show their folder with the home as ~, their branch, worktree and session context', () {
      final s = _read();
      final t1k = _agent(s, 't1k');
      expect(t1k.cwd, '~/shop-api/.worktrees/auth-retry');
      expect(t1k.branch, 'auth-retry');
      expect(t1k.worktree, const AgentWorktree(branch: 'auth-retry', base: 'main'));
      expect(t1k.context, SessionContext.ready);
      expect(_agent(s, 't1m').context, SessionContext.off);
      expect(_agent(s, 't1n').context, isNull);
      expect(t1k.pinId, 'p_1c9e2a');
    });
  });

  test('groups tabs by repository, with its facts and the sysop\'s context, and other tabs by folder', () {
    final s = _read();
    expect(s.folders.map((f) => (f.name, f.path, f.git)), [
      ('shop-api', '~/shop-api', true),
      ('notes', '~/notes', false),
    ]);
    final shop = s.folders.first;
    expect((shop.uncommitted, shop.ahead, shop.upstream), (3, 2, 'origin/main'));
    expect(shop.context?.state, RepoContextState.ready);
    expect(
      {for (final a in s.agents) a.agentId: a.folderId},
      {'t1k': shop.folderId, 't1m': shop.folderId, 't1n': s.folders.last.folderId, 't1p': shop.folderId},
    );
  });

  test('a folder\'s id is stable for its path', () {
    expect(_read().folders.first.folderId, _read().folders.first.folderId);
  });

  test('worktrees and parked sessions', () {
    final s = _read();
    expect(s.worktrees.single.branch, 'retry-jitter');
    expect(s.worktrees.single.createdAt, DateTime.fromMillisecondsSinceEpoch(1796000000000, isUtc: true));
    final parked = s.parked.single;
    expect(
      (parked.title, parked.kind, parked.cwd, parked.missingCwd),
      ('Release 0.1.4', AgentKind.claude, '~/swarmbox', true),
    );
  });

  group('the sysop', () {
    test('its state in the contract\'s words (allow? is approval), its autonomy', () {
      final sysop = _read().sysop!;
      expect(
        (sysop.state, sysop.autonomy, sysop.up, sysop.bus),
        (SysopState.approval, Autonomy.confirmRisky, true, BusState.connected),
      );
    });

    test('its turns are goals, their actions steps; the last action of a running turn is live', () {
      final goal = _read().sysop!.goals.single;
      expect(
        (goal.source, goal.state, goal.targetAgentId, goal.reply),
        (GoalSource.voice, GoalState.waiting, 't1k', null),
      );
      expect(goal.steps.map((s) => (s.stepId, s.state)), [('g12.1', StepState.ok), ('g12.2', StepState.running)]);
    });

    test('the pending action is an approval of its goal, in its tab, with its deadline', () {
      final approval = _read().pending.approvals.single;
      expect(
        (approval.approvalId, approval.goalId, approval.agentId, approval.mode),
        ('p3', 'g12', 't1p', ApprovalMode.approval),
      );
      expect(approval.deadline, DateTime.fromMillisecondsSinceEpoch(1796032737500, isUtc: true));
    });

    test('a veto countdown is a countdown', () {
      final s = _read((j) {
        ((j['sysop']! as Map<String, Object?>)['pending']! as Map<String, Object?>)['mode'] = 'veto';
        return j;
      });
      expect(s.pending.approvals.single.mode, ApprovalMode.countdown);
    });

    test('a question with one option asks for words, as the contract allows', () {
      expect(_read().pending.questions.single.options, isEmpty);
    });

    test('a box without the sysop has none', () {
      final s = _read((j) => {...j, 'sysop': null});
      expect(s.sysop, isNull);
      expect(s.pending.approvals, isEmpty);
      expect(contractErrors('snapshot', s.toJson()), isEmpty);
    });
  });
}
