import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

Agent _t1(FakeBox box) => box.snapshot.agents.singleWhere((a) => a.agentId == 't1');

void main() {
  test('each beat moves the tests on, until they pass, then they start again', () {
    final box = FakeBox.design();
    final script = DemoScript(box);
    expect(_t1(box).progress, 83);
    script.beat();
    expect((_t1(box).state, _t1(box).progress, _t1(box).message), (AgentState.working, 87, 'pytest -q · 124 of 142'));
    while (_t1(box).state != AgentState.done) {
      script.beat();
    }
    expect(_t1(box).message, '142 of 142 passed');
    expect(_t1(box).summary!.attention, SummaryAttention.review, reason: 'the turn ended: the sysop sums it up');
    script.beat();
    expect((_t1(box).state, _t1(box).progress), (AgentState.working, 0));
  });

  test('each working beat pulses what the tab does now, valid against the contract', () {
    final box = FakeBox.design();
    final pulses = <AgentPulseFrame>[];
    box.pulses.listen(pulses.add);
    DemoScript(box).beat();
    expect((pulses.single.agentId, pulses.single.progress), ('t1', 87));
    expect(contractErrors('frame', pulses.single.toJson()), isEmpty);
  });

  test('starting again, it pulses on the first beat of the new run', () {
    final box = FakeBox.design();
    final script = DemoScript(box);
    while (_t1(box).state != AgentState.done) {
      script.beat();
    }
    final pulses = <AgentPulseFrame>[];
    box.pulses.listen(pulses.add);
    script.beat();
    expect((pulses.single.agentId, pulses.single.progress), ('t1', 0));
  });

  test('what it makes the box say is valid against the contract', () {
    final box = FakeBox.design();
    final script = DemoScript(box);
    for (var i = 0; i < 12; i++) {
      for (final e in script.beat()) {
        expect(contractErrors('event', e.toJson()), isEmpty);
      }
    }
    expect(script.beats, 12);
  });

  test('the sysop answers a goal from the app on the next beat, naming the tabs', () {
    final box = FakeBox.design();
    final goal = box.sendGoal('what is everyone doing?');
    DemoScript(box).beat();
    final ended = box.snapshot.sysop!.goals.singleWhere((g) => g.goalId == goal.goalId);
    expect(ended.state, GoalState.done);
    expect(ended.reply, contains('**Auth Retry Fix** (t1)'));
  });

  test('without its tab it does nothing', () {
    final box = FakeBox.design()..closeTab('t1');
    expect(DemoScript(box).beat(), isEmpty);
  });

  group('the everyday demo in Portuguese', () {
    /// The box's own words: the sysop's line, the tabs' messages and summaries, the goals and steps, the reasons.
    List<String> words(Snapshot s) => [
      s.sysop!.sentence,
      for (final a in s.agents) ...[?a.message, ?a.summary?.text],
      for (final g in s.sysop!.goals) ...[g.text, for (final st in g.steps) st.label],
      for (final ap in s.pending.approvals) ...ap.reasons,
    ];

    test("speaks the app's language from the start; commands stay as they are", () {
      final english = words(FakeBox.design().snapshot);
      final box = FakeBox.design();
      DemoScript(box, language: () => 'pt');
      final s = box.snapshot;
      final commands = {'Bash(rm -rf dist)', 'podman compose up', 'sudo'};
      for (final (i, w) in words(s).indexed) {
        if (commands.contains(english[i])) {
          expect(w, english[i], reason: 'a command is not translated');
        } else {
          expect(w, isNot(english[i]), reason: 'not said in Portuguese: ${english[i]}');
        }
      }
      expect(s.pending.approvals.single.text, 'sudo apt-get install -y libpq-dev');
    });

    test('a change of language is said again in the new one, and back', () {
      final english = words(FakeBox.design().snapshot);
      final box = FakeBox.design();
      var language = 'en';
      final script = DemoScript(box, language: () => language);
      expect(words(box.snapshot), english);
      language = 'pt';
      final events = script.voice();
      expect(events, isNotEmpty);
      for (final e in events) {
        expect(contractErrors('event', e.toJson()), isEmpty);
      }
      expect(script.voice(), isEmpty, reason: 'every line already speaks it');
      language = 'en';
      script.voice();
      expect(words(box.snapshot), english);
    });

    test('its beats, its answers and the briefing speak it too', () {
      final box = FakeBox.design();
      final script = DemoScript(box, language: () => 'pt');
      final goal = box.sendGoal('o que todos estão fazendo?');
      script.beat();
      expect(_t1(box).message, 'pytest -q · 124 de 142');
      expect(box.snapshot.sysop!.goals.singleWhere((g) => g.goalId == goal.goalId).reply, startsWith('A box agora:'));
      final briefing = script.voiceBriefing(box.briefing());
      expect(briefing.headline, '2 precisam de você · 1 pronta · 2 trabalhando · 1 worktree pronta');
      expect(briefing.needsYou.first.title, 'Permitir rodar');
    });
  });

  group('the story', () {
    /// Beats until the story reaches [stage] (at most [max]).
    void until(DemoStory story, DemoStoryStage stage, {int max = 60}) {
      for (var i = 0; i < max && story.stage != stage; i++) {
        story.beat();
      }
      expect(story.stage, stage);
    }

    test('gives its goal, works, then holds a high-risk command and waits there for you', () {
      final box = DemoStory.newBox();
      final story = DemoStory(box);
      expect(box.snapshot.agents, isEmpty);
      until(story, DemoStoryStage.approval);
      expect(box.snapshot.sysop!.goals.single.text, DemoStory.goalText);
      final held = box.snapshot.pending.approvals.single;
      expect((held.risk, held.text, held.deadline), (Risk.high, DemoStory.command, null));
      final seq = box.snapshot.headSeq;
      for (var i = 0; i < 10; i++) {
        expect(story.beat(), isEmpty);
      }
      expect((story.stage, story.waiting, box.snapshot.headSeq), (DemoStoryStage.approval, true, seq));
    });

    test('allowed, the agent finishes and its worktree waits to be merged; merged, the story ends', () async {
      final box = DemoStory.newBox();
      final story = DemoStory(box);
      final stages = <DemoStoryStage>[];
      story.stages.listen(stages.add);
      until(story, DemoStoryStage.approval);
      box.decide(box.snapshot.pending.approvals.single.approvalId, allow: true);
      until(story, DemoStoryStage.merge);
      final agent = box.agent(DemoStory.agentId);
      expect((agent.state, agent.summary!.attention), (AgentState.done, SummaryAttention.review));
      expect(box.snapshot.worktrees.single.canMerge, isTrue);
      expect(box.snapshot.sysop!.goals.single.state, GoalState.done);
      expect(story.beat(), isEmpty, reason: 'it waits for the merge');
      box.mergeWorktree(DemoStory.worktreeId, clean: true);
      story.beat();
      expect(story.stage, DemoStoryStage.ended);
      expect(box.snapshot.agents, isEmpty, reason: 'clean: its tab closed with its worktree');
      await pumpEventQueue();
      expect(stages, [
        DemoStoryStage.working,
        DemoStoryStage.approval,
        DemoStoryStage.finishing,
        DemoStoryStage.merge,
        DemoStoryStage.ended,
      ]);
    });

    test('in Portuguese, the box speaks Portuguese: the goal is the Portuguese one', () {
      final box = DemoStory.newBox();
      final story = DemoStory(box, language: () => 'pt');
      until(story, DemoStoryStage.approval);
      expect(box.snapshot.sysop!.goals.single.text, DemoStory.goalTextPt);
    });

    test('waiting on the approval, the sysop names the agent the dialog names', () {
      final box = DemoStory.newBox();
      final story = DemoStory(box);
      until(story, DemoStoryStage.approval);
      final held = box.snapshot.pending.approvals.single;
      expect(box.snapshot.sysop!.sentence, contains(box.agent(held.agentId!).title));
    });

    test('cancelled, the agent asks again', () {
      final box = DemoStory.newBox();
      final story = DemoStory(box);
      until(story, DemoStoryStage.approval);
      final first = box.snapshot.pending.approvals.single.approvalId;
      box.decide(first, allow: false);
      story.beat();
      expect(story.stage, DemoStoryStage.working);
      until(story, DemoStoryStage.approval);
      expect(box.snapshot.pending.approvals.single.approvalId, isNot(first));
    });

    test('what it makes the box say is valid against the contract', () {
      final box = DemoStory.newBox();
      final story = DemoStory(box);
      final events = <BoxEvent>[];
      for (var i = 0; i < 40 && story.stage != DemoStoryStage.ended; i++) {
        events.addAll(story.beat());
        if (story.stage == DemoStoryStage.approval) {
          box.decide(box.snapshot.pending.approvals.single.approvalId, allow: true);
        }
        if (story.stage == DemoStoryStage.merge) box.mergeWorktree(DemoStory.worktreeId);
      }
      expect(story.stage, DemoStoryStage.ended);
      for (final e in events) {
        expect(contractErrors('event', e.toJson()), isEmpty);
      }
    });

    test('a goal you send meanwhile is answered with where the story stands', () {
      final box = DemoStory.newBox();
      final story = DemoStory(box);
      until(story, DemoStoryStage.approval);
      final goal = box.sendGoal('how is it going?');
      story.beat();
      final answered = box.snapshot.sysop!.goals.singleWhere((g) => g.goalId == goal.goalId);
      expect(answered.state, GoalState.done);
      expect(answered.reply, contains(DemoStory.command));
    });
  });
}
