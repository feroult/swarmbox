import 'agent_card.dart';

/// The sysop's context of a repository, as a group's head shows it.
enum RepoContextMark { ready, writing, stuck, failed }

/// The sysop's context of an agent's session, on its row's last line.
enum RowContext { ready, none, off, preparing }

/// An agent in its repository group (design.css `.arow`): its card, and what its three lines say.
final class SessionRow {
  const SessionRow({required this.card, required this.detail, this.inWorktree = false, this.context});

  final AgentCard card;

  /// The second line: its status message, or its folder when it says nothing.
  final String detail;

  /// Its branch is a worktree's (the branch icon on the third line).
  final bool inWorktree;
  final RowContext? context;
}

/// A worktree that waits to be merged (design.css `.wrow`).
final class WorktreeRow {
  const WorktreeRow({
    required this.worktreeId,
    required this.branch,
    required this.base,
    required this.ahead,
    required this.canMerge,
    this.work,
  });

  final String worktreeId;
  final String branch;
  final String base;
  final int ahead;
  final bool canMerge;

  /// Where its work stands.
  final WorkAxis? work;
}

/// A repository, or a folder, and its agents (design.css `.group-h`).
final class SessionGroup {
  const SessionGroup({
    required this.folderId,
    required this.name,
    required this.path,
    required this.accent,
    required this.git,
    required this.rows,
    required this.worktrees,
    required this.worktreeCount,
    this.context,
    this.contextAge,
    this.ahead,
    this.uncommitted,
    this.branch,
    this.behind,
    this.upstream,
  });

  final String folderId;
  final String name;
  final String path;

  /// Its position among the groups: the Studio's accent comes from it.
  final int accent;
  final bool git;
  final List<SessionRow> rows;
  final List<WorktreeRow> worktrees;

  /// Its agents in worktrees and its worktrees that wait.
  final int worktreeCount;
  final RepoContextMark? context;

  /// How long ago its ready context was written, in the box's time.
  final Duration? contextAge;

  /// Commits to push (↑).
  final int? ahead;

  /// Changes not committed (●).
  final int? uncommitted;

  /// The main checkout's branch, and its upstream with the commits it has that the branch has not ([behind]).
  final String? branch;
  final int? behind;
  final String? upstream;
}

/// A session the box can wake (design.css `.srow.parked`).
final class ParkedRow {
  const ParkedRow({
    required this.pinId,
    required this.title,
    required this.sprite,
    required this.place,
    required this.continues,
  });

  final String pinId;
  final String title;
  final String sprite;

  /// Its repository or folder.
  final String place;

  /// It wakes with its conversation (or fresh).
  final bool continues;
}

/// Screen 05: every tab by repository, then the shells, then what is parked.
final class Sessions {
  const Sessions({
    required this.boxName,
    required this.groups,
    required this.shells,
    required this.parked,
    this.pointed,
  });

  final String boxName;
  final List<SessionGroup> groups;
  final List<AgentCard> shells;
  final List<ParkedRow> parked;
  final AgentCard? pointed;

  int get agentCount => groups.fold(0, (n, g) => n + g.rows.length);
  int get busy => groups.fold(0, (n, g) => n + g.rows.where((r) => r.card.isBusy).length);

  /// The tabs that need you now (blocked or failed): what a haptic tells you of when one joins them.
  Set<String> get needingYou => {
    for (final g in groups)
      for (final r in g.rows)
        if (r.card.needsYou) r.card.agentId,
    for (final s in shells)
      if (s.needsYou) s.agentId,
  };
}
