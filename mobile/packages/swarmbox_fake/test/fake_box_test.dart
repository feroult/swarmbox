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
    expect({...texts}..remove('t1'), {...exampleTexts}..remove('t1'));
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
}
