import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';

/// What the actions on an agent need beyond its card: where it runs, and what a Close leaves behind.
final class AgentFacts {
  const AgentFacts({required this.cwd, required this.working, required this.pinned, this.branch, this.worktreeBranch});

  /// Its folder on the box, as the box writes it (`~/code/shop-api`).
  final String cwd;

  /// Working or blocked: a Close stops it mid-task.
  final bool working;

  /// It has a pin: a Close parks the session, to wake later.
  final bool pinned;

  /// The branch it is on, when in git.
  final String? branch;

  /// In a worktree the box made: its branch. A Close keeps the worktree (with the parked session, or as pending).
  final String? worktreeBranch;

  /// What a Close does to its work.
  CloseOutcome get closeOutcome => switch ((pinned, worktreeBranch != null)) {
    (true, true) => CloseOutcome.parkedWithWorktree,
    (true, false) => CloseOutcome.parked,
    (false, true) => CloseOutcome.worktreePending,
    (false, false) => CloseOutcome.ends,
  };
}

/// What becomes of an agent's work when its tab closes (the box's `POST /agents/{id}/close`).
enum CloseOutcome {
  /// The session is parked, to wake with its conversation.
  parked,

  /// The session is parked with its worktree.
  parkedWithWorktree,

  /// Its worktree, and the commits in it, wait to be merged or removed.
  worktreePending,

  /// Nothing is kept to wake.
  ends,
}

/// The facts of agent [agentId] in the linked box's snapshot; null when the box has no such tab.
final agentFactsProvider = Provider.family<AgentFacts?, String>((ref, agentId) {
  final snapshot = ref.watch(boxSnapshotProvider).value;
  final a = snapshot?.agents.where((a) => a.agentId == agentId).firstOrNull;
  if (a == null) return null;
  return AgentFacts(
    cwd: a.cwd,
    working: switch (a.state) {
      wire.AgentState.working || wire.AgentState.blocked || wire.AgentState.stalled => true,
      _ => false,
    },
    pinned: a.pinId != null && a.kind != wire.AgentKind.shell,
    branch: a.branch,
    worktreeBranch: a.worktree?.branch,
  );
});
