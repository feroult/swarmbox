import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'fake_box.dart';

/// Keeps the design's box alive for the demo mode: on each [beat], Auth Retry Fix runs its tests a little further, and
/// when they pass it starts again, so the screens show live work. The caller owns the clock (a timer in the app, a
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
    return [box.setStatus(_agentId, AgentState.working, progress: next, message: _running(next))];
  }

  /// How many beats ran.
  int get beats => _beats;

  static String _running(int progress) => 'pytest -q · ${(_tests * progress / 100).round()} of $_tests';
}
