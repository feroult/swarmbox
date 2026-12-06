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
}
