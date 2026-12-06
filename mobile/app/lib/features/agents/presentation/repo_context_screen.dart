import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/screen_frame.dart';
import '../../files/domain/file_doc.dart';
import '../../files/presentation/markdown_view.dart';
import '../../worktrees/presentation/worktree_words.dart' show sayBriefly, shortAge;
import '../application/repo_context_provider.dart';
import '../application/sessions_provider.dart';
import '../domain/repo_context.dart';
import '../domain/sessions.dart';

/// A repository's context, pushed from its repo sheet: the orientation the sysop writes for the agents that start
/// there, drawn as Markdown (its links to the repository's files open them), with when and from which commit it was
/// written. Rewrite sits at the bottom, in the thumb's reach: a confirm, then a progress row while the sysop writes,
/// and a haptic with a word when the new one is in. Pull to read it again.
class RepoContextScreen extends ConsumerStatefulWidget {
  const RepoContextScreen({super.key, required this.repoId});

  /// The repository's folder id.
  final String repoId;

  @override
  ConsumerState<RepoContextScreen> createState() => _RepoContextScreenState();
}

class _RepoContextScreenState extends ConsumerState<RepoContextScreen> {
  Timer? _tick;

  /// While the box writes it by itself: read again now and then, until it says it is done.
  Timer? _follow;

  String get _id => widget.repoId;

  @override
  void dispose() {
    _tick?.cancel();
    _follow?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(repoContextProvider(_id));
    try {
      await ref.read(repoContextProvider(_id).future);
    } on Object {
      // the screen says the failure
    }
  }

  Future<void> _rewrite(String name, RepoContextView? view) async {
    final l10n = context.l10n;
    final sure = await showConfirm(
      context,
      key: const Key('ctx-rewrite-dialog'),
      title: l10n.repoContextConfirmTitle(name),
      body: l10n.repoContextConfirmBody,
      confirmLabel: l10n.repoContextConfirm,
      confirmKey: const Key('ctx-rewrite-confirm'),
      cancelKey: const Key('ctx-rewrite-cancel'),
    );
    if (!sure || !mounted) return;
    ref.read(hapticsProvider).medium();
    try {
      await ref.read(repoContextRewriteProvider(_id).notifier).start(view);
    } on RepoContextFailure catch (f) {
      if (!mounted) return;
      sayBriefly(context, f.message.isEmpty ? l10n.repoContextFailed : '${l10n.repoContextFailed}: ${f.message}');
    }
  }

  /// How a rewrite ended: a haptic and a word, then the progress row goes.
  void _ended(RewriteProgress progress) {
    final l10n = context.l10n;
    final haptics = ref.read(hapticsProvider);
    switch (progress.phase) {
      case RewritePhase.done:
        haptics.notify();
        sayBriefly(context, l10n.repoContextDone);
      case RewritePhase.failed:
        haptics.heavy();
        sayBriefly(context, l10n.repoContextFailed);
      case RewritePhase.slow:
        sayBriefly(context, l10n.repoContextSlow, duration: const Duration(seconds: 5));
      case RewritePhase.idle || RewritePhase.writing:
        return;
    }
    ref.read(repoContextRewriteProvider(_id).notifier).acknowledge();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(repoContextProvider(_id));
    final progress = ref.watch(repoContextRewriteProvider(_id));
    ref.listen(repoContextRewriteProvider(_id), (before, now) {
      if (before?.busy ?? false) _ended(now);
    });
    // The folder's context as the event stream says it: a write the box began on its own shows, and when it ends
    // the viewer reads the new one.
    ref.listen(sessionsProvider.select((s) => s?.groups.where((g) => g.folderId == _id).firstOrNull?.context), (
      before,
      now,
    ) {
      if (before != now && !ref.read(repoContextRewriteProvider(_id)).busy) ref.invalidate(repoContextProvider(_id));
    });
    // The elapsed time of a running rewrite, once a second.
    if (progress.busy) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    } else {
      _tick?.cancel();
      _tick = null;
    }

    final group = ref.watch(sessionsProvider)?.groups.where((g) => g.folderId == _id).firstOrNull;
    final view = read.value;
    final name = view?.name ?? group?.name ?? '';
    final error = read.hasError ? read.error : null;
    final loaded = read.hasValue;
    // Being written, by this rewrite or one the box runs: the bar shows the progress instead of Rewrite.
    final writing = progress.busy || (group?.context ?? view?.mark) == RepoContextMark.writing;
    if (writing && !progress.busy) {
      _follow ??= Timer.periodic(RepoContextRewrite.every * 2, (_) => ref.invalidate(repoContextProvider(_id)));
    } else {
      _follow?.cancel();
      _follow = null;
    }

    final Widget body;
    if (!loaded && error != null) {
      final unsupported = error is RepoContextFailure && error.code == 'unsupported';
      body = _Empty(
        key: const Key('ctx-problem'),
        icon: Icons.cloud_off_rounded,
        title: unsupported ? l10n.repoContextUnsupported : l10n.repoContextLoadFailed,
        action: unsupported
            ? null
            : TextButton(
                key: const Key('ctx-retry'),
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => unawaited(_refresh()),
                child: Text(l10n.repoContextRetry),
              ),
      );
    } else if (!loaded) {
      body = LoadingSlot(onRetry: () => unawaited(_refresh()), child: const _Skeleton());
    } else if (view == null || (view.text == null && view.error == null)) {
      body = RefreshSlot(
        onRefresh: _refresh,
        child: _Empty(
          key: const Key('ctx-none'),
          icon: Icons.menu_book_rounded,
          title: l10n.repoContextNoneTitle,
          body: writing ? l10n.repoContextFirstWriting : l10n.repoContextNoneBody,
          scrolls: true,
        ),
      );
    } else {
      body = RefreshSlot(
        onRefresh: _refresh,
        child: _Body(view: view, path: group?.path ?? ''),
      );
    }

    return AdaptiveScaffold(
      key: const Key('repo-context-screen'),
      safeBottom: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHead(
            title: name,
            titleKey: const Key('ctx-title'),
            after: [TextSpan(text: l10n.repoContextTitle)],
          ),
          if (view != null) _Facts(view: view, writing: writing),
          Expanded(child: body),
          if (loaded || progress.busy)
            _RewriteBar(
              progress: progress,
              writing: writing,
              first: view?.text == null,
              onRewrite: () => unawaited(_rewrite(name, view)),
            )
          else
            SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ],
      ),
    );
  }

  // Colours of the state word, as the repo sheet tints its row.
  static Color stateColor(SbColors c, RepoContextMark mark) => switch (mark) {
    RepoContextMark.ready => c.success,
    RepoContextMark.writing => c.accentBright,
    RepoContextMark.stuck || RepoContextMark.failed => c.warning,
  };
}

/// Under the head: the state as a word, when it was written and from which commit, and what the context is for.
class _Facts extends StatelessWidget {
  const _Facts({required this.view, required this.writing});

  final RepoContextView view;

  /// Being written now: the word says so, whatever the last read said.
  final bool writing;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final age = view.age;
    final when = age == null
        ? null
        : age.inMinutes < 1
        ? l10n.repoContextWrittenNow
        : l10n.repoContextWritten(shortAge(context, age));
    final from = view.baseCommit == null ? null : l10n.repoContextFrom(view.baseCommit!);
    final mark = writing ? RepoContextMark.writing : view.mark;
    final tone = _RepoContextScreenState.stateColor(c, mark);
    final word = context.l10n.repoHeadContext(mark.name, '').replaceAll(RegExp(r'\s*·\s*$'), '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Column(
        key: const Key('ctx-facts'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  word,
                  key: const Key('ctx-state'),
                  style: SbTheme.sans(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: tone),
                ),
              ),
              if (when != null || from != null)
                Text(
                  [?when, ?from].join(' · '),
                  style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            view.truncated ? '${l10n.repoContextAbout} ${l10n.repoContextCut}' : l10n.repoContextAbout,
            style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// The context: its last failure (when there is one) over its Markdown.
class _Body extends StatelessWidget {
  const _Body({required this.view, required this.path});

  final RepoContextView view;

  /// The repository's folder: the Markdown's relative links resolve from it.
  final String path;

  @override
  Widget build(BuildContext context) {
    final failure = view.mark == RepoContextMark.failed || view.mark == RepoContextMark.stuck;
    final text = view.text;
    final card = failure && view.error != null ? _FailedCard(error: view.error!) : null;
    if (text == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8),
        children: [?card],
      );
    }
    final doc = FileDoc(
      path: path.isEmpty ? 'context.md' : '$path/context.md',
      name: 'context.md',
      dir: path,
      kind: FileViewKind.markdown,
      mime: 'text/markdown',
      size: text.length,
      mtime: view.writtenAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      text: text,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?card,
        Expanded(child: MarkdownView(doc: doc)),
      ],
    );
  }
}

class _FailedCard extends StatelessWidget {
  const _FailedCard({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      key: const Key('ctx-failed'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 20, color: c.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.repoContextFailedTitle,
                  style: SbTheme.sans(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: c.text),
                ),
                const SizedBox(height: 2),
                Text(
                  error,
                  style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The bottom bar: Rewrite (Write the context, before the first), or the progress of the one running.
class _RewriteBar extends StatelessWidget {
  const _RewriteBar({required this.progress, required this.writing, required this.first, required this.onRewrite});

  final RewriteProgress progress;

  /// Being written now (this rewrite, or one the box began): the progress row; the clock only for this rewrite.
  final bool writing;
  final bool first;
  final VoidCallback onRewrite;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final since = progress.since;
    final elapsed = since == null ? Duration.zero : DateTime.now().difference(since);
    final clock = '${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}';
    return Container(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(top: BorderSide(color: c.separator)),
      ),
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
      child: writing
          ? Semantics(
              key: const Key('ctx-writing'),
              container: true,
              liveRegion: true,
              label: l10n.repoContextWritingSpoken,
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 50,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        since == null ? l10n.repoContextWritingSpoken : l10n.repoContextWriting(clock),
                        textAlign: TextAlign.center,
                        style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.text),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          color: c.accentBright,
                          backgroundColor: c.surfaceRaised,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : Semantics(
              container: true,
              identifier: 'repo-context.rewrite',
              child: FilledButton.icon(
                key: const Key('ctx-rewrite'),
                onPressed: onRewrite,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  backgroundColor: c.accentStrong,
                  foregroundColor: c.onAccentStrong,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  textStyle: SbTheme.sans(fontSize: 16, fontWeight: FontWeight.w600),
                  elevation: 0,
                ),
                icon: Icon(first ? Icons.edit_note_rounded : Icons.refresh_rounded, size: 20),
                label: Text(first ? l10n.repoContextWrite : l10n.repoContextRewrite),
              ),
            ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({super.key, required this.icon, required this.title, this.body, this.action, this.scrolls = false});

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  /// Inside a pull to refresh: it scrolls, so the pull reaches it.
  final bool scrolls;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final content = Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: c.textDim),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: c.text),
          ),
          if (body != null) ...[
            const SizedBox(height: 6),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
    if (!scrolls) return Center(child: content);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(child: content),
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(8)),
    );
    return ListView(
      key: const Key('ctx-skeleton'),
      padding: const EdgeInsets.all(20),
      children: [
        bar(160, 18),
        bar(double.infinity, 12),
        bar(double.infinity, 12),
        bar(240, 12),
        const SizedBox(height: 16),
        bar(120, 16),
        bar(double.infinity, 12),
        bar(200, 12),
      ],
    );
  }
}
