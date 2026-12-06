import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_clock.dart';
import '../../../core/connection/box_link.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../domain/sessions.dart';
import 'agent_cards.dart';
import 'agent_pulses.dart';

/// Screen 05 from the linked box, as the Studio's sidebar groups it: agents by repository (in the folders' order,
/// then by tab), then the shells, then the parked sessions. Null without a box.
final sessionsProvider = Provider<Sessions?>((ref) {
  final link = ref.watch(boxLinkProvider);
  final snapshot = ref.watch(boxSnapshotProvider).value;
  if (link == null || snapshot == null) return null;
  final pointedId = ref.watch(sysopHomeProvider)?.pointed?.agentId;
  final now = ref.watch(boxNowProvider);
  final pulses = ref.watch(agentPulsesProvider);
  final agentsByFolder = <String, List<wire.Agent>>{};
  for (final a in snapshot.agents) {
    if (a.kind != wire.AgentKind.shell) (agentsByFolder[a.folderId] ??= []).add(a);
  }
  final folders = {for (final f in snapshot.folders) f.folderId: f};
  final groups = <SessionGroup>[];
  for (final f in snapshot.folders) {
    final agents = [...?agentsByFolder[f.folderId]]..sort((a, b) => a.index.compareTo(b.index));
    final waiting = [
      for (final w in snapshot.worktrees)
        if (w.folderId == f.folderId) w,
    ];
    if (agents.isEmpty && waiting.isEmpty) continue;
    groups.add(
      SessionGroup(
        folderId: f.folderId,
        name: f.name,
        path: f.path,
        accent: groups.length,
        git: f.git,
        rows: [
          for (final a in agents)
            SessionRow(
              card: agentCard(a, pulse: pulses[a.agentId]),
              // The sysop's summary first (sysop-first-design §5), else what the agent says, else where it is.
              detail: agentCard(a).line ?? a.cwd,
              inWorktree: a.worktree != null,
              context: switch (a.context) {
                wire.SessionContext.ready => RowContext.ready,
                wire.SessionContext.none => RowContext.none,
                wire.SessionContext.off => RowContext.off,
                wire.SessionContext.preparing => RowContext.preparing,
                null || wire.SessionContext.unknown => null,
              },
            ),
        ],
        worktrees: [
          for (final w in waiting)
            WorktreeRow(
              worktreeId: w.worktreeId,
              branch: w.branch,
              base: w.base,
              ahead: w.ahead,
              canMerge: w.canMerge,
              work: workAxisOf(w),
            ),
        ],
        worktreeCount: agents.where((a) => a.worktree != null).length + waiting.length,
        context: switch (f.context?.state) {
          wire.RepoContextState.ready => RepoContextMark.ready,
          wire.RepoContextState.writing => RepoContextMark.writing,
          wire.RepoContextState.stuck => RepoContextMark.stuck,
          wire.RepoContextState.failed => RepoContextMark.failed,
          null || wire.RepoContextState.unknown => null,
        },
        contextAge: f.context?.writtenAt == null ? null : now.difference(f.context!.writtenAt!),
        ahead: f.ahead,
        uncommitted: f.uncommitted,
        branch: f.branch,
        behind: f.behind,
        upstream: f.upstream,
      ),
    );
  }
  final cards = {for (final a in snapshot.agents) a.agentId: agentCard(a, pulse: pulses[a.agentId])};
  return Sessions(
    boxName: link.meta.name,
    groups: groups,
    shells: [
      for (final a in snapshot.agents)
        if (a.kind == wire.AgentKind.shell) cards[a.agentId]!,
    ],
    parked: [
      for (final p in snapshot.parked)
        ParkedRow(
          pinId: p.pinId,
          title: p.title,
          sprite: spriteOf(p.kind),
          place: folders[p.folderId]?.name ?? p.cwd,
          continues: p.resume != wire.ResumeMode.fresh,
        ),
    ],
    pointed: pointedId == null ? null : cards[pointedId],
  );
});
