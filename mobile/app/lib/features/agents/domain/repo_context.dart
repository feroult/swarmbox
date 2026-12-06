import 'sessions.dart';

/// A repository's context as its viewer shows it (`GET /repos/{repo}/context`, 1.14): the orientation the sysop
/// writes for the agents that start there. Plain values, no wire types.
final class RepoContextView {
  const RepoContextView({
    required this.name,
    required this.mark,
    this.text,
    this.truncated = false,
    this.writtenAt,
    this.age,
    this.baseCommit,
    this.error,
  });

  final String name;
  final RepoContextMark mark;

  /// The Markdown; null before the first one is written (or when it failed).
  final String? text;
  final bool truncated;

  /// When the text was written, in the box's time, and how long ago.
  final DateTime? writtenAt;
  final Duration? age;

  /// The commit it was written from (short).
  final String? baseCommit;

  /// Why the last write failed, in the box's words.
  final String? error;
}

/// Where a rewrite is: none asked, the sysop writing (since [RewriteProgress.since]), done, failed, or still writing
/// after the app stopped waiting.
enum RewritePhase { idle, writing, done, failed, slow }

final class RewriteProgress {
  const RewriteProgress(this.phase, {this.since, this.error});

  static const idle = RewriteProgress(RewritePhase.idle);

  final RewritePhase phase;

  /// When the person asked, on this device's clock: the elapsed time the progress row shows.
  final DateTime? since;

  /// Why it failed, in the box's words.
  final String? error;

  bool get busy => phase == RewritePhase.writing;
}

/// Whether a read of the context after a rewrite says it ended, and how: [before] is the context when the person
/// asked, [sawWriting] whether a read since said `writing`. Null while it still runs.
RewritePhase? rewriteOutcome(RepoContextView? before, RepoContextView? now, {required bool sawWriting}) {
  if (now == null) return null;
  return switch (now.mark) {
    RepoContextMark.ready when now.writtenAt != null && now.writtenAt != before?.writtenAt => RewritePhase.done,
    RepoContextMark.failed ||
    RepoContextMark.stuck when sawWriting || now.error != before?.error => RewritePhase.failed,
    _ => null,
  };
}
