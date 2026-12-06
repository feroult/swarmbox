import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_clock.dart';
import '../../../core/connection/box_link.dart';
import '../../../core/connection/known.dart';
import '../../agents/application/agent_cards.dart';
import '../../agents/application/agent_pulses.dart';
import '../domain/lens.dart';

/// How many of the sysop's actions in a tab the Lens shows.
const lensSteps = 5;

/// An agent's Lens, by its tab address; null when the box has no such tab (it closed) or there is no box.
final lensProvider = Provider.family<Lens?, String>((ref, agentId) {
  final snapshot = ref.watch(boxSnapshotProvider).value;
  final agent = snapshot?.agents.where((a) => a.agentId == agentId).firstOrNull;
  if (snapshot == null || agent == null) return null;
  final now = ref.watch(boxNowProvider);
  final steps = [
    for (final g in snapshot.sysop?.goals ?? const <wire.Goal>[])
      for (final s in g.steps)
        if (s.agentId == agentId) s,
  ]..sort((a, b) => a.at.compareTo(b.at));
  final today = DateTime.utc(now.year, now.month, now.day);
  return Lens(
    card: agentCard(agent, pulse: ref.watch(agentPulsesProvider.select((p) => p[agentId]))),
    cwd: agent.cwd,
    base: agent.worktree?.base,
    context: switch (agent.context) {
      null || wire.SessionContext.unknown => null,
      wire.SessionContext.ready => LensContext.ready,
      wire.SessionContext.preparing => LensContext.preparing,
      wire.SessionContext.off => LensContext.off,
      wire.SessionContext.none => LensContext.none,
    },
    stateSince: agent.stateSince,
    steps: [
      for (final s in steps.length > lensSteps ? steps.sublist(steps.length - lensSteps) : steps)
        LensStep(
          label: s.label,
          done: s.state != wire.StepState.running,
          failed: s.state == wire.StepState.failed,
          at: s.at,
        ),
    ],
    stepsToday: steps.where((s) => !s.at.isBefore(today)).length,
  );
});

/// The Lens as the app knows it (M70): unknown until the first snapshot (the Lens shows its skeleton), absent when the
/// box's state has no such tab (it closed: the closed view), else the Lens.
final knownLensProvider = Provider.family<Known<Lens>, String>((ref, agentId) {
  return ref.watch(knownSnapshotProvider).then((_) => Known.of(ref.watch(lensProvider(agentId))));
});

/// How long ago [since] was, in the box's time; null without it.
final elapsedProvider = Provider.family<Duration?, DateTime?>((ref, since) {
  if (since == null) return null;
  final d = ref.watch(boxNowProvider).difference(since);
  return d.isNegative ? Duration.zero : d;
});
