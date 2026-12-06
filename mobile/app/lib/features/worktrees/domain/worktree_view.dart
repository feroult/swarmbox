/// How a file changed against the worktree's base.
enum FileChangeKind { added, modified, deleted, renamed, copied, typeChanged, unknown }

/// Why Merge is not offered, besides a conflict: the base is gone, the HEAD is detached, or another worktree has the
/// base checked out.
enum MergeBlockReason { baseMissing, detachedHead, baseElsewhere, unknown }

/// What the worktree screen's bottom action is: Merge, Resolve with the sysop (a conflict), or none (with its reason).
enum WorktreePrimary { merge, resolve, none }

/// Why there is no primary action.
enum NoMergeReason { nothingToMerge, landed, blocked, mainDirty }

/// A commit of the worktree not on its base.
final class CommitRow {
  const CommitRow({required this.sha, required this.subject, required this.author, required this.time});

  final String sha;
  final String subject;
  final String author;
  final DateTime time;
}

/// A file the worktree changed against its base.
final class ChangedFileRow {
  const ChangedFileRow({required this.path, required this.change, required this.added, required this.deleted});

  /// Relative to the worktree's root.
  final String path;
  final FileChangeKind change;
  final int added;
  final int deleted;

  String get name => path.split('/').last;

  /// The folder it is in, `''` at the root.
  String get dir {
    final i = path.lastIndexOf('/');
    return i < 0 ? '' : path.substring(0, i);
  }
}

/// What a push does now: the pre-push hook, or git sending.
enum PushStep { hook, send, unknown }

/// How a push stands: running, pushed, or failed.
enum PushOutcome { running, pushed, failed, unknown }

/// A push of the repository's main checkout, as it runs.
final class PushView {
  const PushView({
    required this.jobId,
    required this.outcome,
    required this.step,
    required this.branch,
    required this.elapsed,
    required this.output,
    this.hook,
    this.upstream,
    this.error,
    this.commits,
  });

  final String jobId;
  final PushOutcome outcome;
  final PushStep step;
  final String branch;
  final Duration elapsed;

  /// The output's tail.
  final String output;

  /// The hook's name (`pre-push`), when the repository has one.
  final String? hook;
  final String? upstream;
  final String? error;

  /// Commits sent, once pushed.
  final int? commits;

  bool get running => outcome == PushOutcome.running;
}

/// The repository's main checkout: what Merge writes into and Push sends.
final class MainCheckoutView {
  const MainCheckoutView({
    required this.uncommitted,
    required this.ahead,
    required this.behind,
    this.branch,
    this.upstream,
    this.push,
  });

  final String? branch;
  final int uncommitted;
  final String? upstream;

  /// Commits not on the upstream: what Push sends.
  final int ahead;
  final int behind;
  final PushView? push;

  /// Push can be started: a branch with an upstream, nothing uncommitted, and no push running.
  bool get canPush => branch != null && upstream != null && uncommitted == 0 && !(push?.running ?? false);
}

/// One worktree in full, as its screen shows it.
final class WorktreeView {
  const WorktreeView({
    required this.worktreeId,
    required this.path,
    required this.base,
    required this.head,
    required this.ahead,
    required this.behind,
    required this.uncommitted,
    required this.canMerge,
    required this.landed,
    required this.main,
    this.branch,
    this.block,
    this.conflictFiles = const [],
    this.commits = const [],
    this.files = const [],
    this.filesTotal = 0,
    this.insertions = 0,
    this.deletions = 0,
  });

  final String worktreeId;

  /// With the home as `~`.
  final String path;

  /// Null on a detached HEAD.
  final String? branch;
  final String base;
  final String head;
  final int ahead;
  final int behind;
  final int uncommitted;
  final bool canMerge;
  final MergeBlockReason? block;
  final bool landed;
  final List<String> conflictFiles;

  /// Newest first; at most 50 of [ahead].
  final List<CommitRow> commits;

  /// At most 100 of [filesTotal].
  final List<ChangedFileRow> files;
  final int filesTotal;
  final int insertions;
  final int deletions;
  final MainCheckoutView main;

  /// Its name: the branch, or the HEAD when detached.
  String get name => branch ?? head;

  /// A dry-run merge into the base would conflict (nothing else blocks it).
  bool get conflict => !canMerge && block == null && (conflictFiles.isNotEmpty || ahead > 0);

  /// The bottom action: Resolve with the sysop when in conflict, Merge when there is something to merge and nothing
  /// stops it, none otherwise ([noMergeReason] says why).
  WorktreePrimary get primary {
    if (conflict) return WorktreePrimary.resolve;
    return noMergeReason == null ? WorktreePrimary.merge : WorktreePrimary.none;
  }

  /// Why Merge is not offered; null when it is (or when the worktree is in conflict).
  NoMergeReason? get noMergeReason {
    if (conflict) return null;
    if (block != null) return NoMergeReason.blocked;
    if (landed && ahead == 0) return NoMergeReason.landed;
    if (ahead == 0) return NoMergeReason.nothingToMerge;
    if (main.uncommitted > 0) return NoMergeReason.mainDirty;
    if (!canMerge) return NoMergeReason.blocked;
    return null;
  }

  /// Removing it loses work, so the box needs `force`: commits not in the base, or files not committed.
  bool get removeLosesWork => (ahead > 0 && !landed) || uncommitted > 0;
}
