import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../router/routes.dart';
import '../../notifications/application/notification_prefs_provider.dart';
import '../../notifications/domain/notification_item.dart';
import '../domain/unified_diff.dart';
import '../domain/worktree_view.dart';

/// Whether the box serves a worktree in full (`worktrees.detail`, m-v1 1.9): the home's worktree rows open its screen
/// only then.
final worktreeScreenAvailableProvider = Provider<bool>((ref) {
  ref.watch(boxLinkStatusProvider); // the capabilities arrive with the box's meta, after the link
  final link = ref.watch(boxLinkProvider);
  return link != null && link.kind != LinkKind.studio && link.capabilities.contains(BoxCapability.worktreesDetail);
});

/// Whether the box pushes a repository's main checkout (`worktrees.push`).
final worktreePushAvailableProvider = Provider<bool>((ref) {
  ref.watch(boxLinkStatusProvider);
  final link = ref.watch(boxLinkProvider);
  return link != null && link.capabilities.contains(BoxCapability.worktreesPush);
});

/// A worktree read or command the box refused, or that did not reach it: [code] is the box's (`dirty_worktree`,
/// `push_running`, `no_such_worktree`…, or `unreachable`), [message] its words.
final class WorktreeFailure implements Exception {
  const WorktreeFailure(this.code, [this.message = '']);

  final String code;
  final String message;

  /// The worktree is no longer there (merged and removed elsewhere, or removed).
  bool get gone => code == 'no_such_worktree' || code == 'not_found';

  @override
  String toString() => 'WorktreeFailure($code: $message)';
}

Future<T> _guard<T>(Future<T> Function(BoxLink link) run, Ref ref) async {
  final link = ref.read(boxLinkProvider);
  if (link == null) throw const WorktreeFailure('unreachable');
  try {
    return await run(link);
  } on LinkRefusal catch (r) {
    throw WorktreeFailure(r.code, r.message);
  } on WorktreeFailure {
    rethrow;
  } on Exception {
    throw const WorktreeFailure('unreachable');
  }
}

/// One worktree in full, read when its screen opens and again on a pull or after a command.
final worktreeDetailProvider = FutureProvider.autoDispose.family<WorktreeView, String>(
  (ref, worktreeId) => _guard((link) async => worktreeViewOf(await link.worktreeDetail(worktreeId)), ref),
);

/// One file's diff against the base, read when its page is shown.
final worktreeFileDiffProvider = FutureProvider.autoDispose.family<FileDiff, (String, String)>((ref, key) {
  final (worktreeId, file) = key;
  return _guard((link) async {
    final d = await link.worktreeDiff(worktreeId, file: file);
    return parseUnifiedDiff(d.text, truncated: d.truncated);
  }, ref);
});

/// How a merge ended: merged (and removed when [cleaned]), or a conflict with its files.
final class MergeResult {
  const MergeResult({required this.merged, required this.conflict, this.files = const [], this.cleaned = false});

  final bool merged;
  final bool conflict;
  final List<String> files;
  final bool cleaned;
}

/// How a sync ended: synced, or a conflict the box aborted (the worktree left as it was).
final class SyncResult {
  const SyncResult({required this.synced, required this.conflict, this.files = const []});

  final bool synced;
  final bool conflict;
  final List<String> files;
}

/// The worktree screen's commands: merge, sync and remove, each through the linked box. They throw a
/// [WorktreeFailure] the screen says.
final worktreeActionsProvider = Provider<WorktreeActions>(WorktreeActions.new);

class WorktreeActions {
  WorktreeActions(this._ref);

  final Ref _ref;

  /// Merges [worktreeId] into its base: [squash] as one commit, [clean] removing the worktree and its branch after.
  Future<MergeResult> merge(String worktreeId, {required bool squash, required bool clean}) => _guard((link) async {
    final r = await link.mergeWorktree(worktreeId, squash: squash, clean: clean);
    return MergeResult(merged: r.merged, conflict: r.conflict, files: r.files, cleaned: r.merged && clean);
  }, _ref);

  /// Brings the base's new commits in, by a merge or a [rebase].
  Future<SyncResult> sync(String worktreeId, {required bool rebase}) => _guard((link) async {
    final r = await link.syncWorktree(worktreeId, rebase: rebase);
    return SyncResult(synced: r.synced, conflict: r.conflict, files: r.files);
  }, _ref);

  /// Deletes the worktree and its branch; [force] loses its unmerged commits and uncommitted files.
  Future<void> remove(String worktreeId, {required bool force}) =>
      _guard((link) => link.removeWorktree(worktreeId, force: force), _ref);
}

/// The words of the notification a push that ends in the background shows, in the app's language (the screen gives
/// them when it starts the push).
final class PushNotice {
  const PushNotice({required this.pushed, required this.failed});

  /// The title and body once it is pushed.
  final (String, String) Function(PushView push) pushed;

  /// The title and body when it failed.
  final (String, String) Function(PushView push) failed;
}

/// The push of a worktree's repository, as it runs: started from the screen (or found running when it opens), read
/// every second until it ends. It goes on when its sheet is dismissed; when it ends while the app is in the
/// background, a local notification says how it went.
final worktreePushProvider = NotifierProvider.autoDispose.family<WorktreePushNotifier, PushView?, String>(
  WorktreePushNotifier.new,
);

class WorktreePushNotifier extends Notifier<PushView?> {
  WorktreePushNotifier(this.worktreeId);

  final String worktreeId;
  StreamSubscription<wire.PushJob>? _follow;
  KeepAliveLink? _alive;
  PushNotice? _notice;

  /// How often a running push is read.
  static Duration every = const Duration(seconds: 1);

  @override
  PushView? build() {
    ref.onDispose(() => unawaited(_follow?.cancel()));
    return null;
  }

  /// Starts the push; throws a [WorktreeFailure] when the box refuses it (`push_running`, `dirty_base`, `no_remote`…).
  Future<void> start({PushNotice? notice}) async {
    _notice = notice;
    final started = await _guard((link) => link.pushWorktree(worktreeId), ref);
    if (!ref.mounted) return;
    state = pushViewOf(started.job);
    _followNow();
  }

  /// Follows a push already running (seen in the detail when the screen opened).
  void attach(PushView running, {PushNotice? notice}) {
    _notice ??= notice;
    if (_follow != null) return;
    state = running;
    if (running.running) _followNow();
  }

  /// Forgets a push that ended, so the screen no longer shows it.
  void dismiss() {
    if (state?.running ?? false) return;
    state = null;
  }

  void _followNow() {
    final link = ref.read(boxLinkProvider);
    if (link == null) return;
    _alive ??= ref.keepAlive(); // the sheet may close: the push is still followed, to say how it ended
    unawaited(_follow?.cancel());
    _follow = link
        .followPush(worktreeId, every: every)
        .listen(
          (job) {
            if (!ref.mounted) return;
            final view = pushViewOf(job);
            state = view;
            if (!view.running) _ended(view);
          },
          onError: (Object _) => _release(),
          onDone: _release,
        );
  }

  void _ended(PushView view) {
    ref.invalidate(worktreeDetailProvider(worktreeId));
    final inFront = (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;
    final notice = _notice;
    if (!inFront && notice != null) {
      final prefs = ref.read(notificationPrefsProvider);
      if (prefs.isEnabled(NotificationKind.finishedGoal)) {
        final failed = view.outcome == PushOutcome.failed;
        final (title, body) = failed ? notice.failed(view) : notice.pushed(view);
        final key = 'push:${view.jobId}';
        unawaited(
          ref
              .read(notificationDriverProvider)
              .show(
                NotificationItem(
                  id: notificationIdFor(key),
                  dedupeKey: key,
                  // A push that ends is a job that finished: it follows the "finished" switch of Settings.
                  kind: NotificationKind.finishedGoal,
                  urgency: failed ? NotificationUrgency.warn : NotificationUrgency.info,
                  title: title,
                  body: body,
                  route: Routes.worktree(worktreeId),
                  tag: key,
                ),
                denyLabel: '',
                allowLabel: '',
              )
              .catchError((Object _) {}),
        );
      }
    }
    _release();
  }

  void _release() {
    _follow = null;
    _alive?.close();
    _alive = null;
  }
}

// ---- The wire's worktree, as the screen's ----

/// A worktree's detail as its screen shows it.
WorktreeView worktreeViewOf(wire.WorktreeDetail d) => WorktreeView(
  worktreeId: d.worktreeId,
  path: d.path,
  branch: d.branch,
  base: d.base,
  head: d.head,
  ahead: d.ahead,
  behind: d.behind,
  uncommitted: d.uncommitted,
  canMerge: d.canMerge,
  block: switch (d.mergeBlock) {
    null => null,
    wire.MergeBlock.baseMissing => MergeBlockReason.baseMissing,
    wire.MergeBlock.detachedHead => MergeBlockReason.detachedHead,
    wire.MergeBlock.baseCheckedOutElsewhere => MergeBlockReason.baseElsewhere,
    wire.MergeBlock.unknown => MergeBlockReason.unknown,
  },
  landed: d.landed,
  conflictFiles: d.conflictFiles,
  commits: [for (final c in d.commits) CommitRow(sha: c.sha, subject: c.subject, author: c.author, time: c.time)],
  files: [
    for (final f in d.files)
      ChangedFileRow(
        path: f.path,
        change: switch (f.status) {
          wire.FileChange.added => FileChangeKind.added,
          wire.FileChange.modified => FileChangeKind.modified,
          wire.FileChange.deleted => FileChangeKind.deleted,
          wire.FileChange.renamed => FileChangeKind.renamed,
          wire.FileChange.copied => FileChangeKind.copied,
          wire.FileChange.typeChanged => FileChangeKind.typeChanged,
          wire.FileChange.unknown => FileChangeKind.unknown,
        },
        added: f.added,
        deleted: f.deleted,
      ),
  ],
  filesTotal: d.diffstat.files,
  insertions: d.diffstat.insertions,
  deletions: d.diffstat.deletions,
  main: MainCheckoutView(
    branch: d.main.branch,
    uncommitted: d.main.uncommitted,
    upstream: d.main.upstream,
    ahead: d.main.ahead,
    behind: d.main.behind,
    push: d.main.push == null ? null : pushViewOf(d.main.push!),
  ),
);

/// A push job as the screen shows it.
PushView pushViewOf(wire.PushJob j) => PushView(
  jobId: j.jobId,
  outcome: switch (j.state) {
    wire.PushState.pushing => PushOutcome.running,
    wire.PushState.pushed => PushOutcome.pushed,
    wire.PushState.pushFailed => PushOutcome.failed,
    wire.PushState.unknown => PushOutcome.unknown,
  },
  step: switch (j.phase) {
    wire.PushPhase.hook => PushStep.hook,
    wire.PushPhase.send => PushStep.send,
    wire.PushPhase.unknown => PushStep.unknown,
  },
  hook: j.hook,
  branch: j.branch,
  upstream: j.upstream,
  elapsed: Duration(milliseconds: j.elapsedMs),
  output: j.output,
  error: j.error,
  commits: j.commits,
);
