import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../../core/connection/box_link.dart';

/// The linked box in one line, for the hello screen: its name, its tabs, how many agents are busy, what waits for you.
typedef BoxSummary = ({String name, int tabs, int busy, int waiting, bool demo});

/// An agent (not a shell) that works or waits counts as busy, as the design's "AGENTS · 4 · 2 busy".
bool isBusy(Agent a) => a.kind != AgentKind.shell && (a.state == AgentState.working || a.state == AgentState.blocked);

/// Null without a linked box.
final boxSummaryProvider = Provider<BoxSummary?>((ref) {
  final link = ref.watch(boxLinkProvider);
  final snapshot = ref.watch(boxSnapshotProvider).value;
  if (link == null || snapshot == null) return null;
  return (
    name: link.meta.name,
    tabs: snapshot.agents.length,
    busy: snapshot.agents.where(isBusy).length,
    waiting: snapshot.pending.approvals.length + snapshot.pending.questions.length,
    demo: link.isDemo,
  );
});
