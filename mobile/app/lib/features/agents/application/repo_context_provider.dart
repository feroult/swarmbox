import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../domain/repo_context.dart';
import '../domain/sessions.dart';

/// Whether the box serves a repository's context (`repos.context`, m-v1 1.14): the repo sheet's Context row opens its
/// viewer only then.
final repoContextAvailableProvider = Provider<bool>((ref) {
  ref.watch(boxLinkStatusProvider); // the capabilities arrive with the box's meta, after the link
  final link = ref.watch(boxLinkProvider);
  return link != null && link.kind != LinkKind.studio && link.capabilities.contains(BoxCapability.reposContext);
});

/// A context read or rewrite the box refused, or that did not reach it: [code] is the box's (`no_such_repo`,
/// `unsupported`…, or `unreachable`), [message] its words.
final class RepoContextFailure implements Exception {
  const RepoContextFailure(this.code, [this.message = '']);

  final String code;
  final String message;

  @override
  String toString() => 'RepoContextFailure($code: $message)';
}

Future<T> _guard<T>(Future<T> Function(BoxLink link) run, Ref ref) async {
  final link = ref.read(boxLinkProvider);
  if (link == null) throw const RepoContextFailure('unreachable');
  try {
    return await run(link);
  } on LinkRefusal catch (r) {
    throw RepoContextFailure(r.code, r.message);
  } on Exception {
    throw const RepoContextFailure('unreachable');
  }
}

/// [d] as the viewer shows it.
RepoContextView repoContextViewOf(wire.RepoContextDetail d) => RepoContextView(
  name: d.name,
  mark: switch (d.state) {
    wire.RepoContextState.ready => RepoContextMark.ready,
    wire.RepoContextState.writing => RepoContextMark.writing,
    wire.RepoContextState.stuck => RepoContextMark.stuck,
    wire.RepoContextState.failed || wire.RepoContextState.unknown => RepoContextMark.failed,
  },
  text: d.text,
  truncated: d.truncated,
  writtenAt: d.writtenAt,
  age: d.ageSec == null ? null : Duration(seconds: d.ageSec!),
  baseCommit: d.baseCommit,
  error: d.error,
);

Future<RepoContextView?> _read(Ref ref, String repoId) => _guard((link) async {
  try {
    return repoContextViewOf(await link.repoContext(repoId));
  } on LinkRefusal catch (r) {
    if (r.code == 'no_context') return null; // none written yet: the viewer offers to write the first
    rethrow;
  }
}, ref);

/// A repository's context (by folder id), read when its viewer opens and again on a pull or when a rewrite ends;
/// null when the sysop has written none yet.
final repoContextProvider = FutureProvider.autoDispose.family<RepoContextView?, String>(_read);

/// A rewrite of a repository's context, as it runs: asked from the viewer, then read every few seconds until the
/// sysop has written the new one (or failed). It goes on when the viewer is left, so coming back shows it still
/// running.
final repoContextRewriteProvider = NotifierProvider.autoDispose.family<RepoContextRewrite, RewriteProgress, String>(
  RepoContextRewrite.new,
);

class RepoContextRewrite extends Notifier<RewriteProgress> {
  RepoContextRewrite(this.repoId);

  final String repoId;
  Timer? _timer;
  KeepAliveLink? _alive;

  /// How often a running rewrite is read, and how long the app waits before it says it is slow.
  static Duration every = const Duration(seconds: 2);
  static Duration patience = const Duration(minutes: 4);

  @override
  RewriteProgress build() {
    ref.onDispose(() => _timer?.cancel());
    return RewriteProgress.idle;
  }

  /// Asks the sysop to write it again; throws a [RepoContextFailure] when the box refuses. [before] is what the viewer
  /// shows now: the rewrite has ended when a read differs from it.
  Future<void> start(RepoContextView? before) async {
    if (state.busy) return;
    await _guard((link) => link.rewriteRepoContext(repoId), ref);
    if (!ref.mounted) return;
    final since = DateTime.now();
    state = RewriteProgress(RewritePhase.writing, since: since);
    _alive ??= ref.keepAlive();
    var sawWriting = false;
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) async {
      RepoContextView? now;
      try {
        now = await _read(ref, repoId);
      } on RepoContextFailure {
        return; // a read that failed: the next tick tries again
      }
      if (!ref.mounted || !state.busy) return;
      if (now?.mark == RepoContextMark.writing) sawWriting = true;
      final outcome = rewriteOutcome(before, now, sawWriting: sawWriting);
      if (outcome != null) {
        _end(RewriteProgress(outcome, since: since, error: outcome == RewritePhase.failed ? now?.error : null));
      } else if (DateTime.now().difference(since) >= patience) {
        _end(RewriteProgress(RewritePhase.slow, since: since));
      }
    });
  }

  /// The viewer has said how it ended: back to idle.
  void acknowledge() {
    if (!state.busy) state = RewriteProgress.idle;
  }

  void _end(RewriteProgress done) {
    _timer?.cancel();
    _timer = null;
    state = done;
    ref.invalidate(repoContextProvider(repoId));
    _alive?.close();
    _alive = null;
  }
}
