import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'fake_box.dart';

/// Keeps the design's box alive for the demo mode: on each [beat], Auth Retry Fix runs its tests a little further, and
/// when they pass it starts again, so the screens show live work; and the sysop answers what was asked of it with a
/// look at the box (its tabs, what they say, a file and a web page), so its words can be seen. The caller owns the clock (a timer in the app, a
/// plain loop in tests).
class DemoScript {
  DemoScript(this.box);

  final FakeBox box;

  /// How far each beat moves the tests.
  static const step = 4;

  static const _agentId = 't1';
  static const _tests = 142;

  int _beats = 0;

  /// One beat of the demo; returns the events it caused.
  List<BoxEvent> beat() {
    _beats++;
    return [..._answer(), ..._work()];
  }

  /// The goals the app sent and the sysop has not taken yet, answered.
  List<BoxEvent> _answer() => [
    for (final g in box.snapshot.sysop?.goals ?? const <Goal>[])
      if (g.state == GoalState.queued) box.endGoal(g.goalId, GoalState.done, reply: _look()),
  ];

  /// The sysop's look at the box: each tab by name and id, with its summary or what it is doing.
  String _look() {
    final lines = [
      for (final a in box.snapshot.agents) '- **${a.title}** (${a.agentId}): ${a.summary?.text ?? a.state.name}',
    ];
    return 'Here is the box now:\n${lines.join('\n')}\n\n'
        'The service is described in ~/shop-api/README.md, and the guide is at https://swarmbox.dev/docs.';
  }

  List<BoxEvent> _work() {
    final agent = box.snapshot.agents.where((a) => a.agentId == _agentId).firstOrNull;
    if (agent == null) return const [];
    final progress = agent.progress ?? 0;
    if (agent.state == AgentState.done) {
      return [box.setStatus(_agentId, AgentState.working, progress: 0, message: _running(0))];
    }
    if (progress + step >= 100) {
      // The turn ended: the sysop sums it up (sysop-first-design §3.2).
      final done = box.setStatus(_agentId, AgentState.done, message: '$_tests of $_tests passed');
      final summary = box.setSummary(
        _agentId,
        AgentSummary(
          text: 'Ran the retry tests: all $_tests pass after the expiry fix. The diff is ready for review.',
          attention: SummaryAttention.review,
          at: done.ts,
          trigger: SummaryTrigger.turn,
          state: AgentState.done,
          prompt: 1,
        ),
      );
      return [done, summary];
    }
    final next = progress + step;
    final status = box.setStatus(_agentId, AgentState.working, progress: next, message: _running(next));
    // What it does this very second, live (`agent.pulse`): the card's line follows it.
    box.pulse(_agentId, PulseKind.test, 'pytest -q (${(_tests * next / 100).round()}/$_tests)', progress: next);
    return [status];
  }

  /// How many beats ran.
  int get beats => _beats;

  static String _running(int progress) => 'pytest -q · ${(_tests * progress / 100).round()} of $_tests';
}
