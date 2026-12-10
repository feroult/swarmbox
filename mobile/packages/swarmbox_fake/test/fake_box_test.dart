import 'dart:convert';
import 'dart:io';

import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

/// A clock that moves only when told, from the design's 09:43:54.
class _Clock {
  DateTime now = DateTime.utc(2026, 11, 30, 9, 43, 54);
  DateTime call() => now;
}

FakeBox _box(_Clock clock) => FakeBox.design(clock: clock.call);

/// A short script of what a box does in a minute: a tab works, the sysop asks, steps, says, an approval is decided.
void _minute(FakeBox box) {
  box
    ..setStatus('t1', AgentState.working, progress: 90, message: 'pytest -q · 128 of 142')
    ..ask(
      const Question(
        questionId: 'q7',
        goalId: 'g42',
        text: 'Install it now?',
        options: ['yes', 'no'],
        state: QuestionState.pending,
      ),
    )
    ..answer('q7', option: 0)
    ..decide('ap_9', allow: true)
    ..step(
      Step(
        stepId: 'g42.4',
        goalId: 'g42',
        fn: 'run',
        label: 'run shop-api · installed',
        agentId: 't5',
        state: StepState.ok,
        at: DateTime.utc(2026, 11, 30, 9, 44, 10),
      ),
    )
    ..say('g42', 'libpq-dev is installed; the tests run again.')
    ..setStatus('t1', AgentState.done, message: '142 of 142')
    ..endGoal('g42', GoalState.done, reply: 'The build is green.')
    ..closeTab('t6');
}

void main() {
  test('it starts as the contract\'s design box, its summaries at the moments of its screens', () {
    Object? withoutSummaries(Object? json) {
      final m = json! as Map<String, Object?>;
      return {
        ...m,
        'agents': [
          for (final a in m['agents']! as List<Object?>) {...a! as Map<String, Object?>}..remove('summary'),
        ],
      };
    }

    final example = jsonDecode(
      File('../../../contracts/m-v1/examples/snapshot/the-design-box.json').readAsStringSync(),
    );
    final box = FakeBox.design(clock: () => DateTime.utc(2026, 11, 30, 9, 43, 54));
    expect(withoutSummaries(jsonDecode(jsonEncode(box.snapshot.toJson()))), withoutSummaries(example));
    final texts = {for (final a in box.snapshot.agents) a.agentId: a.summary?.text};
    final exampleTexts = {
      for (final a in (example as Map<String, Object?>)['agents']! as List<Object?>)
        (a! as Map<String, Object?>)['agent_id']:
            ((a as Map<String, Object?>)['summary'] as Map<String, Object?>?)?['text'],
    };
    expect(
      {...texts}
        ..remove('t1')
        ..remove('t2'),
      {...exampleTexts}
        ..remove('t1')
        ..remove('t2'),
    );
  });

  test('the blocked tab\'s summary speaks of the action its dialog asks for', () {
    final t2 = _box(_Clock()).snapshot.agents.singleWhere((a) => a.agentId == 't2');
    expect(t2.state, AgentState.blocked);
    expect(t2.summary!.text, contains('rm -rf dist'));
    expect(t2.message, contains('rm -rf dist'));
  });

  test('on another day, the design box is moved to now: its approval still has its 47 seconds', () {
    final now = DateTime.utc(2027, 3, 1, 12);
    final box = FakeBox.design(clock: () => now);
    expect(box.snapshot.pending.approvals.single.deadline, now.add(const Duration(seconds: 47)));
    expect(box.meta.serverTime, now);
    expect(contractErrors('snapshot', box.snapshot.toJson()), isEmpty);
    expect(box.decide('ap_9', allow: true).seq, box.snapshot.headSeq);
  });

  test('every example of the contract is embedded, and as it is on disk', () {
    final dir = Directory('../../../contracts/m-v1/examples');
    final onDisk = {
      for (final f in dir.listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.json') && !f.path.contains('/invalid/'))
          f.path.substring(dir.path.length + 1): jsonDecode(f.readAsStringSync()),
    };
    expect({for (final e in contractExamples.entries) e.key: jsonDecode(e.value)}, onDisk);
  });

  test('the state gallery adds a tab in each state a card shows, and waiting work in each state', () {
    final box = FakeBox.design();
    final events = <BoxEvent>[];
    box.events.listen(events.add);
    box.addStateGallery();
    final states = box.snapshot.agents.map((a) => a.state).toSet();
    expect(states, containsAll(AgentState.values.where((s) => s != AgentState.unknown)));
    expect(box.snapshot.agents.any((a) => (a.background ?? 0) > 0), isTrue);
    expect(box.snapshot.agents.any((a) => a.context == SessionContext.preparing), isTrue);
    expect(
      box.snapshot.worktrees.map((w) => (w.uncommitted > 0, w.conflicts > 0)),
      containsAll([(true, false), (false, true)]),
    );
    for (final e in events) {
      expect(contractErrors('event', e.toJson()), isEmpty);
    }
  });

  test('everything it says is valid against the contract', () {
    final clock = _Clock();
    final box = _box(clock);
    final sent = <BoxEvent>[];
    box.events.listen(sent.add);
    _minute(box);
    expect(sent, hasLength(9));
    for (final e in sent) {
      expect(contractErrors('event', e.toJson()), isEmpty, reason: e.type);
    }
    expect(contractErrors('snapshot', box.snapshot.toJson()), isEmpty);
    expect(contractErrors('meta', box.meta.toJson()), isEmpty);
  });

  test('its state is the first state with its journal applied, and the seqs have no gap', () {
    final box = _box(_Clock());
    final first = box.snapshot;
    _minute(box);
    final journal = box.journalSince(first.headSeq)!;
    for (var i = 1; i < journal.length; i++) {
      expect(journal[i - 1].seq.isFollowedBy(journal[i].seq), isTrue);
    }
    expect(
      journal.fold(first, (s, e) => s.apply(e)).copyWith(serverTime: first.serverTime),
      box.snapshot.copyWith(serverTime: first.serverTime),
    );
    expect(box.meta.headSeq, box.snapshot.headSeq);
  });

  group('the journal', () {
    test('gives the events after a seq, and nothing after the head', () {
      final box = _box(_Clock());
      final head = box.snapshot.headSeq;
      box
        ..setSysop(state: SysopState.working)
        ..setSysop(state: SysopState.approval);
      expect(box.journalSince(head)!.map((e) => e.seq.n), [head.n + 1, head.n + 2]);
      expect(box.journalSince(box.snapshot.headSeq), isEmpty);
    });

    test('asks for a reload from a seq it no longer keeps, of another epoch, or from the future', () {
      final box = FakeBox(snapshot: FakeBox.design().snapshot, meta: FakeBox.design().meta, retention: 2);
      final head = box.snapshot.headSeq;
      for (var i = 0; i < 4; i++) {
        box.setSysop(queueLen: i);
      }
      expect(box.journalSince(head), isNull);
      expect(box.journalSince(Seq('e6', head.n)), isNull);
      expect(box.journalSince(Seq(head.epoch, head.n + 99)), isNull);
      expect(box.journalSince(Seq(head.epoch, head.n + 2))!.length, 2);
    });

    test('after a reset, a new epoch starts from 0', () {
      final box = _box(_Clock());
      final old = box.snapshot.headSeq;
      box.resetJournal('e8');
      expect(box.snapshot.headSeq, const Seq('e8', 0));
      expect(box.journalSince(old), isNull);
      expect(box.setSysop(queueLen: 2).seq, const Seq('e8', 1));
    });
  });

  group('what a person does', () {
    test('Allow resolves the approval, by this device', () {
      final box = _box(_Clock());
      final event = box.decide('ap_9', allow: true, deviceId: 'd_2');
      expect(
        event.data,
        const EventData.approvalResolved(
          ApprovalResolved(approvalId: 'ap_9', state: ApprovalState.allowed, decidedBy: 'd_2'),
        ),
      );
      expect(event.origin, const EventOrigin(source: OriginSource.app, deviceId: 'd_2'));
      expect(box.snapshot.pending.approvals, isEmpty);
    });

    test('Cancel resolves it as cancelled', () {
      final box = _box(_Clock());
      expect((box.decide('ap_9', allow: false).data as ApprovalResolvedEvent).resolved.state, ApprovalState.cancelled);
    });

    test('deciding after the deadline expires it and is refused', () {
      final clock = _Clock();
      final box = _box(clock);
      clock.now = DateTime.utc(2026, 11, 30, 9, 45);
      expect(
        () => box.decide('ap_9', allow: true),
        throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', 'approval_expired')),
      );
      expect(box.snapshot.pending.approvals, isEmpty);
    });

    test('deciding what is not pending is refused', () {
      final box = _box(_Clock())..decide('ap_9', allow: true);
      expect(
        () => box.decide('ap_9', allow: true),
        throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', 'no_such_approval')),
      );
    });

    test('an answer is an option or words, never both or neither', () {
      final asked = Question.fromJson(
        FakeBox.example('event/12-question.pending.json')['data']! as Map<String, Object?>,
      );
      final box = _box(_Clock())..ask(asked);
      expect(() => box.answer('q3'), throwsA(isA<FakeBoxRefusal>()));
      expect(() => box.answer('q3', option: 0, text: 'x'), throwsA(isA<FakeBoxRefusal>()));
      expect(() => box.answer('q3', option: 3), throwsA(isA<FakeBoxRefusal>()));
      final event = box.answer('q3', option: 1);
      expect((event.data as QuestionResolvedEvent).resolved.answer, 'podman (tab 6)');
      expect(box.snapshot.pending.questions, isEmpty);
    });

    test('a goal joins the conversation queued, with the client id that sent it', () {
      final box = _box(_Clock());
      final goal = box.sendGoal(
        'run the linters',
        targetAgentId: 't3',
        clientId: '019ad4f2-6c1e-7a3b-9f20-5b8e1c0d7a99',
      );
      final last = box.snapshot.sysop!.goals.last;
      expect(last, goal);
      expect((last.state, last.source, last.targetAgentId), (GoalState.queued, GoalSource.app, 't3'));
    });

    test('a goal without words, or to a tab that is not there, is refused', () {
      final box = _box(_Clock());
      expect(() => box.sendGoal('  '), throwsA(isA<FakeBoxRefusal>()));
      expect(
        () => box.sendGoal('go', targetAgentId: 't99'),
        throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', 'no_such_agent')),
      );
    });
  });

  test('live events arrive in seq order, and stop when it closes', () async {
    final box = _box(_Clock());
    final seen = <int>[];
    final done = box.events.listen((e) => seen.add(e.seq.n)).asFuture<void>();
    _minute(box);
    box.close();
    await done;
    final head = FakeBox.design().snapshot.headSeq.n;
    expect(seen, [for (var i = 1; i <= 9; i++) head + i]);
  });

  group('the commands of 1.3', () {
    Agent agent(FakeBox box, String id) => box.snapshot.agents.singleWhere((a) => a.agentId == id);

    test('the design box has summaries: a stale one, one that waits, one to review', () {
      final box = _box(_Clock());
      final t1 = agent(box, 't1');
      expect(t1.summary!.at.isBefore(t1.stateSince!), isTrue, reason: 'stale: written before it went back to work');
      expect(agent(box, 't2').summary!.attention, SummaryAttention.waiting);
      expect(agent(box, 't4').summary!.attention, SummaryAttention.review);
      expect(contractErrors('snapshot', box.snapshot.toJson()), isEmpty);
      expect(box.meta.has('summaries'), isTrue);
    });

    test('stop ends the live goal and what it held', () {
      final box = _box(_Clock());
      box.stop();
      expect(box.snapshot.sysop!.goals.where((g) => g.isLive), isEmpty);
      expect(box.snapshot.pending.approvals, isEmpty);
    });

    test('input into a blocked agent answers its dialog; a line to run waits for it', () {
      final box = _box(_Clock());
      expect(
        () => box.send('t2', input: false, text: 'ls'),
        throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', 'dialog_open')),
      );
      box.send('t2', input: true, text: '1');
      expect(agent(box, 't2').state, AgentState.working);
      box.send('t3', input: false, text: 'make test');
      expect((agent(box, 't3').state, agent(box, 't3').message), (AgentState.working, 'make test'));
    });

    test('a summary asked for comes as the agent\'s update, valid against the contract', () {
      final box = _box(_Clock());
      final event = box.requestSummary('t2');
      expect(event.data, isA<AgentUpdated>());
      expect(contractErrors('event', event.toJson()), isEmpty);
      expect(agent(box, 't2').summary!.trigger, SummaryTrigger.asked);
    });

    test('a screen: lines from the tab\'s state, a sig that changes with them, valid against the contract', () {
      final box = _box(_Clock());
      final before = box.screen('t2');
      expect(contractErrors('screen', before.toJson()), isEmpty);
      expect(before.lines, contains('  Do you want to proceed?'));
      expect(box.screen('t2').sig, before.sig);
      box.send('t2', input: true, text: '1');
      expect(box.screen('t2').sig, isNot(before.sig));
    });

    test('a recording\'s words become a goal from the voice', () {
      final box = _box(_Clock());
      final goal = box.sendVoice('run the tests', agentHint: 't1');
      expect((goal.source, goal.targetAgentId), (GoalSource.appVoice, 't1'));
    });
  });
  group('deterministic commands (1.7)', () {
    Matcher refusal(String code) => throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', code));

    test('createAgent opens a tab with a fresh id, in the known folder, and everything is valid', () {
      final box = _box(_Clock());
      final sent = <BoxEvent>[];
      box.events.listen(sent.add);
      final a = box.createAgent(kind: 'shell', cwd: '~/shop-api', title: 'Logs');
      expect((a.kind, a.title, a.folderId), (AgentKind.shell, 'Logs', 'f_3a9c1e07b2d4f611'));
      expect(box.snapshot.agents.map((x) => x.agentId).toSet(), hasLength(box.snapshot.agents.length));
      expect(box.createAgent(kind: 'claude').agentId, isNot(a.agentId));
      expect(() => box.createAgent(kind: 'emacs'), refusal('bad_body'));
      for (final e in sent) {
        expect(contractErrors('event', e.toJson()), isEmpty, reason: e.type);
      }
    });

    test('createAgent with new_folder makes the folder first, and refuses one already there (1.18)', () {
      final box = _box(_Clock());
      final sent = <BoxEvent>[];
      box.events.listen(sent.add);
      const git = NewFolderRequest(gitInit: true);
      final a = box.createAgent(kind: 'claude', cwd: '~/billing', newFolder: git);
      final made = box.snapshot.folders.singleWhere((f) => f.path == '~/billing');
      expect((made.git, a.folderId, a.cwd), (true, made.folderId, '~/billing'));
      expect(box.fileList('~').entries.map((e) => e.name), contains('billing'));
      expect(box.fileList('~/billing').entries.single.name, '.git');
      box.createAgent(kind: 'shell', cwd: '~/notes/plain', newFolder: const NewFolderRequest(gitInit: false));
      expect(box.fileList('~/notes/plain').entries, isEmpty);
      expect(() => box.createAgent(kind: 'claude', cwd: '~/billing', newFolder: git), refusal('folder_exists'));
      expect(() => box.createAgent(kind: 'claude', cwd: '~/shop-api', newFolder: git), refusal('folder_exists'));
      expect(() => box.createAgent(kind: 'claude', newFolder: git), refusal('bad_body'));
      expect(
        () => box.createAgent(kind: 'claude', cwd: '~/x', worktreeChoice: 'new', newFolder: git),
        refusal('bad_body'),
      );
      expect(box.snapshot.folders.where((f) => f.path == '~/x'), isEmpty, reason: 'nothing made when refused');
      for (final e in sent) {
        expect(contractErrors('event', e.toJson()), isEmpty, reason: e.type);
      }
    });

    test('closeAgent, renameAgent and interruptAgent', () {
      final box = _box(_Clock());
      box.renameAgent('t3', ' New name ');
      expect(box.agent('t3').title, 'New name');
      expect(() => box.renameAgent('t3', ' '), refusal('bad_body'));
      box.interruptAgent('t1');
      expect(box.agent('t1').state, AgentState.idle);
      box.closeAgent('t3');
      expect(() => box.agent('t3'), refusal('no_such_agent'));
    });

    test('closing a pinned agent parks it; with dropPin it goes', () {
      final box = _box(_Clock());
      box.closeAgent('t2');
      expect(box.snapshot.parked.map((p) => p.title), contains('Backoff Cap'));
      expect(contractErrors('snapshot', box.snapshot.toJson()), isEmpty);
      box.closeAgent('t4', dropPin: true);
      expect(box.snapshot.parked.map((p) => p.title), isNot(contains('Rate Limits')));
    });

    test('respondDialog needs the dialog open now; then the tab goes on working', () {
      final box = _box(_Clock());
      const dialog = DialogDescriptor(
        dialogId: 'dlg_t2_1',
        kind: DialogKind.permission,
        title: 'Run it',
        risk: Risk.medium,
        options: [
          DialogOption(id: 'allow_once', label: 'Allow once', style: DialogOptionStyle.primary),
          DialogOption(id: 'deny', label: 'Deny', style: DialogOptionStyle.danger),
        ],
      );
      box.emit(
        const EventData.agentDialogOpened(AgentDialogOpened(agentId: 't2', dialog: dialog)),
        subject: const EventSubject(agentId: 't2'),
      );
      expect(() => box.respondDialog('t2', 'allow_once', dialogId: 'dlg_old'), refusal('dialog_expired'));
      expect(() => box.respondDialog('t2', 'nope', dialogId: 'dlg_t2_1'), refusal('bad_body'));
      box.respondDialog('t2', 'allow_once', dialogId: 'dlg_t2_1', deviceId: 'd_2');
      expect((box.agent('t2').dialog, box.agent('t2').state), (null, AgentState.working));
      expect(() => box.respondDialog('t2', 'deny', dialogId: 'dlg_t2_1'), refusal('dialog_expired'));
    });

    test('wakeParked opens its tab and removes the record; waking again says it is live', () {
      final box = _box(_Clock());
      final woken = box.wakeParked('p_5f3a90');
      expect(woken.alreadyLive, isFalse);
      expect(box.snapshot.parked, isEmpty);
      expect(box.agent(woken.agent.agentId).pinId, 'p_5f3a90');
      expect(box.wakeParked('p_5f3a90').alreadyLive, isTrue);
      expect(() => box.wakeParked('p_nope'), refusal('no_such_pin'));
    });

    test('mergeWorktree: clean removes it; a conflict leaves it and says so', () {
      final box = _box(_Clock());
      final conflicted = box.snapshot.worktrees.single.copyWith(worktreeId: 'wt_c', canMerge: false, conflicts: 2);
      box.emit(EventData.worktreeUpdated(conflicted));
      final bad = box.mergeWorktree('wt_c');
      expect((bad.ok, bad.merged, bad.conflict, bad.files.length), (false, false, true, 2));
      expect(box.snapshot.worktrees, hasLength(2));
      final good = box.mergeWorktree('wt_retry-jitter');
      expect((good.ok, good.merged, good.conflict), (true, true, false));
      expect(box.snapshot.worktrees.map((w) => w.worktreeId), ['wt_c']);
      expect(() => box.mergeWorktree('wt_nope'), refusal('no_such_worktree'));
    });

    test('resetSysop and updateSysopConfig', () {
      final box = _box(_Clock());
      box.updateSysopConfig(Autonomy.fullAuto);
      expect(box.snapshot.sysop!.autonomy, Autonomy.fullAuto);
      expect(() => box.updateSysopConfig(Autonomy.unknown), refusal('bad_body'));
      box.resetSysop();
      expect((box.snapshot.sysop!.state, box.snapshot.sysop!.queueLen), (SysopState.idle, 0));
    });

    test('transcribeVoice answers words and confidence and makes no goal', () {
      final box = _box(_Clock());
      final goals = box.snapshot.sysop!.goals.length;
      final r = box.transcribeVoice('run the tests', confidence: 0.4, riskyHint: true);
      expect(
        (r.text, r.confidence, r.riskyHint, r.state),
        ('run the tests', 0.4, true, VoiceTranscribeState.transcribed),
      );
      expect(box.transcribeVoice(' ').state, VoiceTranscribeState.nothingHeard);
      expect(box.snapshot.sysop!.goals, hasLength(goals));
    });

    test('briefing prioritizes needs_you, completed, working, and worktrees_ready and validates against contract', () {
      final box = _box(_Clock());
      expect(box.meta.has('briefing'), isTrue);
      final b = box.briefing(since: Seq('e7', 10450));
      expect(contractErrors('briefing', b.toJson()), isEmpty);
      expect(b.headline.length, lessThanOrEqualTo(160));
      expect(b.needsYou.map((i) => i.kind), containsAll([BriefingItemKind.approval, BriefingItemKind.blocked]));
      expect(b.completed.map((i) => i.agentId), contains('t4'));
      expect(b.working.map((i) => i.agentId), contains('t1'));
      expect(b.worktreesReady.map((w) => w.worktreeId), ['wt_retry-jitter']);
      expect(b.sinceSeq, Seq('e7', 10450));
    });
  });
}
