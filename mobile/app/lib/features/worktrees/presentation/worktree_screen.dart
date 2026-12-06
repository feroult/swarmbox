import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../sysop/application/commands.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/worktree_provider.dart';
import '../domain/worktree_view.dart';
import 'merge_sheet.dart';
import 'push_sheet.dart';
import 'worktree_words.dart';

/// A worktree, pushed from its home row: the branch → its base and chips for what it holds, its commits and changed
/// files as lists (a file pushes its diff), the main checkout it merges into with Push, and Remove last. The primary
/// action sits at the bottom, under the thumb: Merge into the base (a sheet of options), or Resolve with the Sysop
/// when a merge would conflict. Sync, Push and Remove are also in the head's menu. Pull to read it again.
class WorktreeScreen extends ConsumerStatefulWidget {
  const WorktreeScreen({super.key, required this.worktreeId, this.openMerge = false});

  final String worktreeId;

  /// Opens the merge sheet once the worktree is read, when Merge is what it offers (home's Merge, M71).
  final bool openMerge;

  @override
  ConsumerState<WorktreeScreen> createState() => _WorktreeScreenState();
}

class _WorktreeScreenState extends ConsumerState<WorktreeScreen> {
  bool _busy = false;
  bool _pushSheetOpen = false;
  bool _mergeOffered = false;

  String get _id => widget.worktreeId;

  Future<void> _refresh() async {
    ref.invalidate(worktreeDetailProvider(_id));
    try {
      await ref.read(worktreeDetailProvider(_id).future);
    } on Object {
      // The screen shows the failure.
    }
  }

  PushNotice _notice(BuildContext context) {
    final l10n = context.l10n;
    return PushNotice(
      pushed: (p) => (l10n.wtPushNoticePushed(p.branch), l10n.wtPushNoticePushedBody(p.commits ?? 0, p.upstream ?? '')),
      failed: (p) => (
        l10n.wtPushNoticeFailed(p.branch),
        (p.error ?? '').trim().isEmpty ? l10n.wtPushNoticeFailedBody : p.error!.trim(),
      ),
    );
  }

  /// Runs [action] with the screen marked busy (the primary action waits), saying a refusal in words; its result, or
  /// null when it was refused. What follows (a dialog, a sheet) comes after, with the screen no longer busy.
  Future<T?> _run<T>(Future<T> Function() action) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await action();
    } on WorktreeFailure catch (f) {
      if (mounted) sayBriefly(context, worktreeFailureWords(context, f));
    } on CommandFailure catch (f) {
      if (mounted) sayBriefly(context, context.failureWords(f.kind));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return null;
  }

  Future<void> _merge(WorktreeView view) async {
    final choice = await showMergeSheet(context, view);
    if (choice == null || !mounted) return;
    final l10n = context.l10n;
    if (choice.clean) {
      final sure = await showConfirm(
        context,
        key: const Key('wt-merge-confirm'),
        title: l10n.wtMergeConfirmTitle(view.name),
        body: l10n.wtMergeConfirmBody(view.base, view.name),
        confirmLabel: l10n.wtMergeConfirmOk,
        confirmKey: const Key('wt-merge-confirm-ok'),
        confirmIdentifier: 'worktree.merge-confirm',
      );
      if (!sure || !mounted) return;
    }
    final result = await _run(
      () => ref.read(worktreeActionsProvider).merge(_id, squash: choice.squash, clean: choice.clean),
    );
    if (result == null || !mounted) return;
    if (result.conflict) {
      ref.read(hapticsProvider).notify();
      ref.invalidate(worktreeDetailProvider(_id));
      final files = result.files.isEmpty ? '' : '\n\n${result.files.join('\n')}';
      final escalate = await showConfirm(
        context,
        key: const Key('merge-conflict-dialog'),
        title: l10n.mergeConflictTitle,
        body: '${l10n.mergeConflictBody(view.name, view.base)}$files',
        confirmLabel: l10n.mergeConflictEscalate,
        confirmKey: const Key('merge-conflict-escalate'),
        cancelKey: const Key('merge-conflict-cancel'),
      );
      if (escalate && mounted) await _run(() => _askSysop(_conflictGoal(view, result.files)));
      return;
    }
    ref.read(hapticsProvider).medium();
    if (result.cleaned) {
      sayBriefly(context, l10n.wtMergedRemoved(view.name, view.base));
      _leave();
    } else {
      sayBriefly(context, l10n.mergedInto(view.name, view.base));
      ref.invalidate(worktreeDetailProvider(_id));
    }
  }

  String _conflictGoal(WorktreeView view, List<String> files) => files.isEmpty
      ? context.l10n.mergeConflictGoal(view.name, view.base)
      : context.l10n.mergeConflictGoalFiles(view.name, view.base, files.join(', '));

  /// Hands [goal] to the sysop and shows the conversation, where it answers.
  Future<void> _askSysop(String goal) async {
    ref.read(hapticsProvider).light();
    await ref.read(sysopCommandsProvider).sendGoal(goal);
    if (mounted) unawaited(context.push(Routes.sysopChat));
  }

  Future<void> _resolve(WorktreeView view) => _run(() => _askSysop(_conflictGoal(view, view.conflictFiles)));

  Future<void> _sync(WorktreeView view) async {
    final l10n = context.l10n;
    final rebase = await showActionSheet<bool>(
      context,
      title: l10n.wtSyncTitle(view.behind, view.base),
      actions: [
        SbAction(key: const Key('wt-sync-merge'), label: l10n.wtSyncMerge(view.base), value: false, icon: 'merge-sm'),
        SbAction(key: const Key('wt-sync-rebase'), label: l10n.wtSyncRebase(view.base), value: true, icon: 'branch-sm'),
      ],
    );
    if (rebase == null || !mounted) return;
    final result = await _run(() => ref.read(worktreeActionsProvider).sync(_id, rebase: rebase));
    if (result == null || !mounted) return;
    ref.invalidate(worktreeDetailProvider(_id));
    if (!result.conflict) {
      ref.read(hapticsProvider).medium();
      sayBriefly(context, l10n.wtSynced(view.base));
      return;
    }
    ref.read(hapticsProvider).notify();
    final files = result.files.isEmpty ? '' : '\n\n${result.files.join('\n')}';
    final escalate = await showConfirm(
      context,
      key: const Key('wt-sync-conflict'),
      title: l10n.wtSyncConflictTitle,
      body: '${l10n.wtSyncConflictBody(view.base)}$files',
      confirmLabel: l10n.mergeConflictEscalate,
      confirmKey: const Key('wt-sync-conflict-escalate'),
    );
    if (escalate && mounted) {
      await _run(() => _askSysop(l10n.wtSyncConflictGoal(view.base, view.name, result.files.join(', '))));
    }
  }

  Future<void> _push() async {
    final notifier = ref.read(worktreePushProvider(_id).notifier);
    final current = ref.read(worktreePushProvider(_id));
    if (current == null || !current.running) {
      final notice = _notice(context);
      final started = await _run(() async {
        await notifier.start(notice: notice);
        return true;
      });
      if (started == null || !mounted) return;
    }
    await _openPushSheet();
  }

  Future<void> _openPushSheet() async {
    // The box's last push, seen in the detail: the sheet shows it.
    final last = ref.read(worktreeDetailProvider(_id)).value?.main.push;
    if (last != null && ref.read(worktreePushProvider(_id)) == null) {
      ref.read(worktreePushProvider(_id).notifier).attach(last, notice: _notice(context));
    }
    _pushSheetOpen = true;
    await showPushSheet(context, _id);
    _pushSheetOpen = false;
    if (!mounted) return;
    // An ended push was seen in the sheet: the screen no longer needs to show it.
    ref.read(worktreePushProvider(_id).notifier).dismiss();
  }

  Future<void> _remove(WorktreeView view) async {
    final l10n = context.l10n;
    final force = view.removeLosesWork;
    final String body;
    if (force) {
      final lost = [
        if (view.ahead > 0 && !view.landed) l10n.wtRemoveLosesCommits(view.ahead, view.base),
        if (view.uncommitted > 0) l10n.wtRemoveLosesFiles(view.uncommitted),
      ];
      body = l10n.wtRemoveLoses(lost.length == 2 ? l10n.wtRemoveAnd(lost[0], lost[1]) : lost.first);
    } else {
      body = l10n.wtRemoveSafe(view.base);
    }
    final sure = await showConfirm(
      context,
      key: const Key('wt-remove-confirm'),
      title: l10n.wtRemoveTitle(view.name),
      body: body,
      confirmLabel: l10n.wtRemoveOk,
      destructive: true,
      confirmKey: const Key('wt-remove-ok'),
      cancelKey: const Key('wt-remove-cancel'),
    );
    if (!sure || !mounted) return;
    // Work that would be lost for good: the phone's biometric too (elsewhere the confirm above was the explicit one).
    if (force) {
      final ok = await ref
          .read(sysopCommandsProvider)
          .attest(reason: l10n.wtRemoveStepUp(view.name), confirm: () async => true);
      if (!ok || !mounted) return;
    }
    final removed = await _run(() async {
      await ref.read(worktreeActionsProvider).remove(_id, force: force);
      return true;
    });
    if (removed == null || !mounted) return;
    ref.read(hapticsProvider).heavy();
    sayBriefly(context, l10n.wtRemoved(view.name));
    _leave();
  }

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.sysop);

  Future<void> _menu(WorktreeView view) async {
    final l10n = context.l10n;
    final canPush = ref.read(worktreePushAvailableProvider) && view.main.branch != null;
    final choice = await showActionSheet<String>(
      context,
      title: l10n.branchToBase(view.name, view.base),
      actions: [
        SbAction(key: const Key('wt-menu-sync'), label: l10n.wtSync(view.base), value: 'sync', icon: 'refresh-sm'),
        if (canPush)
          SbAction(
            key: const Key('wt-menu-push'),
            label: l10n.wtPushMain(view.main.branch!),
            value: 'push',
            icon: 'send',
          ),
        SbAction(key: const Key('wt-menu-remove'), label: l10n.wtRemove, value: 'remove', icon: 'x', destructive: true),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'sync':
        await _sync(view);
      case 'push':
        await _push();
      case 'remove':
        await _remove(view);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final detail = ref.watch(worktreeDetailProvider(_id));
    final push = ref.watch(worktreePushProvider(_id));
    // A push found running when the screen opens: followed from here on.
    ref.listen(worktreeDetailProvider(_id), (_, next) {
      final running = next.value?.main.push;
      if (running != null && running.running) {
        ref.read(worktreePushProvider(_id).notifier).attach(running, notice: _notice(context));
      }
    });
    // A push that ends while its sheet is closed: said here, with a haptic.
    ref.listen(worktreePushProvider(_id), (before, now) {
      if (before == null || !before.running || now == null || now.running || _pushSheetOpen) return;
      final ok = now.outcome == PushOutcome.pushed;
      ref.read(hapticsProvider).play(ok ? SbHaptic.medium : SbHaptic.notify);
      sayBriefly(context, ok ? l10n.wtPushStepDone(now.commits ?? 0) : l10n.wtPushFailed);
    });
    final view = detail.value;
    if (widget.openMerge && !_mergeOffered && view != null) {
      _mergeOffered = true;
      if (view.primary == WorktreePrimary.merge) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_merge(view));
        });
      }
    }
    final error = detail.hasError ? detail.error : null;
    final gone = error is WorktreeFailure && error.gone;

    final Widget body;
    if (view == null && error != null) {
      body = _Problem(
        icon: gone ? Icons.check_circle_outline_rounded : Icons.cloud_off_rounded,
        title: gone
            ? l10n.wtGone
            : (error is WorktreeFailure && error.code == 'unsupported' ? l10n.wtUnsupported : l10n.wtLoadFailed),
        body: gone ? l10n.wtGoneBody : null,
        onRetry: gone ? null : () => unawaited(_refresh()),
      );
    } else if (view == null) {
      body = LoadingSlot(onRetry: () => unawaited(_refresh()), child: const _Skeleton());
    } else {
      body = RefreshSlot(
        onRefresh: _refresh,
        child: _Body(
          view: view,
          push: push ?? view.main.push,
          pushAvailable: ref.watch(worktreePushAvailableProvider),
          onCommit: (commit) => unawaited(showCommitSheet(context, commit)),
          onFile: (file) => unawaited(context.push(Routes.worktreeDiff(_id, file.path))),
          onPush: () => unawaited(_push()),
          onOpenPush: () => unawaited(_openPushSheet()),
          onRemove: () => unawaited(_remove(view)),
        ),
      );
    }

    return AdaptiveScaffold(
      key: const Key('worktree-screen'),
      safeBottom: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHead(
            title: view?.name ?? '',
            titleKey: const Key('wt-title'),
            after: [if (view != null) TextSpan(text: '→ ${view.base}')],
            trailing: view == null
                ? null
                : IconButton(
                    key: const Key('wt-menu'),
                    tooltip: l10n.wtMore,
                    constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                    onPressed: () => unawaited(_menu(view)),
                    icon: Icon(
                      isCupertino(context) ? Icons.more_horiz_rounded : Icons.more_vert_rounded,
                      color: c.textMuted,
                    ),
                  ),
          ),
          Expanded(child: body),
          if (view != null)
            _PrimaryBar(
              view: view,
              busy: _busy,
              onMerge: () => unawaited(_merge(view)),
              onResolve: () => unawaited(_resolve(view)),
            )
          else
            SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.view,
    required this.push,
    required this.pushAvailable,
    required this.onCommit,
    required this.onFile,
    required this.onPush,
    required this.onOpenPush,
    required this.onRemove,
  });

  final WorktreeView view;
  final PushView? push;
  final bool pushAvailable;
  final ValueChanged<CommitRow> onCommit;
  final ValueChanged<ChangedFileRow> onFile;
  final VoidCallback onPush;
  final VoidCallback onOpenPush;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final now = DateTime.now();
    return ListView(
      key: const Key('wt-list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _Header(view: view),
        if (view.conflict) _ConflictCard(view: view),
        SetHead(l10n.wtCommits),
        if (view.commits.isEmpty)
          SetFoot(l10n.wtNoCommits, first: true)
        else ...[
          SetGroup(
            children: [
              for (final commit in view.commits)
                SetRow(
                  key: Key('wt-commit-${commit.sha}'),
                  label: commit.subject,
                  detail: '${commit.sha} · ${commit.author} · ${shortAge(context, now.difference(commit.time))}',
                  semanticsLabel: l10n.wtCommitSpoken(
                    commit.subject,
                    commit.sha,
                    commit.author,
                    shortAge(context, now.difference(commit.time)),
                  ),
                  onTap: () => onCommit(commit),
                ),
            ],
          ),
          if (view.ahead > view.commits.length) SetFoot(l10n.wtCommitsMore(view.commits.length, view.ahead)),
        ],
        SetHead(l10n.wtFilesHead(view.insertions, view.deletions)),
        if (view.files.isEmpty)
          SetFoot(l10n.wtNoFiles(view.base), first: true)
        else ...[
          SetGroup(
            children: [
              for (final f in view.files)
                SetRow(
                  key: Key('wt-file-${f.path}'),
                  label: f.name,
                  detail: f.dir.isEmpty ? null : f.dir,
                  leading: Icon(fileChangeIcon(f.change), size: 20, color: fileChangeColor(c, f.change)),
                  trailing: LineCounts(added: f.added, deleted: f.deleted),
                  semanticsLabel: l10n.wtFileSpoken(f.path, f.change.name, f.added, f.deleted),
                  onTap: () => onFile(f),
                ),
            ],
          ),
          if (view.filesTotal > view.files.length) SetFoot(l10n.wtFilesMore(view.files.length, view.filesTotal)),
        ],
        if (view.uncommitted > 0) SetFoot(l10n.wtUncommittedNote(view.uncommitted), first: view.files.isEmpty),
        if (view.main.branch != null) ...[
          SetHead(l10n.wtMain),
          SetGroup(
            children: [
              _MainRow(main: view.main, push: push, pushAvailable: pushAvailable, onPush: onPush, onOpen: onOpenPush),
            ],
          ),
        ],
        const SizedBox(height: 20),
        SetGroup(
          children: [
            SetRow(
              key: const Key('wt-remove'),
              label: l10n.wtRemove,
              labelColor: c.danger,
              leading: Icon(Icons.delete_outline_rounded, size: 20, color: c.danger),
              chevron: false,
              onTap: onRemove,
            ),
          ],
        ),
        const RefreshStamp(),
      ],
    );
  }
}

/// Under the head: where the worktree is, then chips for what it holds (ahead, behind, changed, a conflict).
class _Header extends StatelessWidget {
  const _Header({required this.view});

  final WorktreeView view;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            view.branch == null ? '${l10n.wtDetached(view.head)} · ${view.path}' : view.path,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
          ),
          const SizedBox(height: 10),
          Wrap(
            key: const Key('wt-chips'),
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(
                key: const Key('wt-chip-ahead'),
                icon: Icons.arrow_upward_rounded,
                text: l10n.wtAhead(view.ahead),
                color: view.ahead > 0 ? c.accent : c.textDim,
              ),
              if (view.behind > 0)
                _Chip(
                  key: const Key('wt-chip-behind'),
                  icon: Icons.arrow_downward_rounded,
                  text: l10n.wtBehind(view.behind),
                  color: c.textMuted,
                ),
              if (view.uncommitted > 0)
                _Chip(
                  key: const Key('wt-chip-changed'),
                  icon: Icons.edit_outlined,
                  text: l10n.wtChanged(view.uncommitted),
                  color: c.warning,
                ),
              if (view.conflict)
                _Chip(
                  key: const Key('wt-chip-conflict'),
                  icon: Icons.warning_amber_rounded,
                  text: l10n.wtConflictChip,
                  color: c.danger,
                ),
              if (view.landed && view.ahead == 0)
                _Chip(
                  key: const Key('wt-chip-landed'),
                  icon: Icons.check_circle_outline_rounded,
                  text: l10n.wtLandedChip(view.base),
                  color: c.success,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 28),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, fontWeight: FontWeight.w600, color: color),
          ),
        ),
      ],
    ),
  );
}

/// A merge would conflict: in which files, and that the Sysop can resolve it (the bottom action).
class _ConflictCard extends StatelessWidget {
  const _ConflictCard({required this.view});

  final WorktreeView view;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Container(
      key: const Key('wt-conflict'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.danger.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: c.danger),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.wtConflictTitle(view.base),
                  style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.wtConflictBody,
            style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.textMuted),
          ),
          if (view.conflictFiles.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final f in view.conflictFiles)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  f,
                  style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.danger),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// The main checkout: its branch, what it would push and where; Push on the right, or the push's state (a tap shows
/// its sheet).
class _MainRow extends StatelessWidget {
  const _MainRow({
    required this.main,
    required this.push,
    required this.pushAvailable,
    required this.onPush,
    required this.onOpen,
  });

  final MainCheckoutView main;
  final PushView? push;
  final bool pushAvailable;
  final VoidCallback onPush;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final parts = [
      if (main.upstream == null) l10n.wtMainNoUpstream else l10n.wtMainToPush(main.ahead),
      if (main.uncommitted > 0) l10n.wtMainDirty(main.uncommitted),
    ];
    final p = push;
    final Widget? trailing;
    if (p != null) {
      final (word, color) = switch (p.outcome) {
        PushOutcome.running => (l10n.wtPushing, c.accent),
        PushOutcome.pushed => (l10n.wtPushed, c.success),
        PushOutcome.failed || PushOutcome.unknown => (l10n.wtPushFailed, c.danger),
      };
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (p.running)
            SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color))
          else
            Icon(
              p.outcome == PushOutcome.pushed ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              size: 16,
              color: color,
            ),
          const SizedBox(width: 6),
          Text(
            word,
            style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: color),
          ),
        ],
      );
    } else if (pushAvailable && main.ahead > 0 && main.upstream != null) {
      trailing = FilledButton.tonalIcon(
        key: const Key('wt-push'),
        onPressed: main.canPush ? onPush : null,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          backgroundColor: c.accentBg,
          foregroundColor: c.accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        icon: const Icon(Icons.arrow_upward_rounded, size: 16),
        label: Text(l10n.wtPush, style: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600)),
      );
    } else {
      trailing = null;
    }
    return SetRow(
      key: const Key('wt-main'),
      label: main.upstream == null ? main.branch! : l10n.branchToBase(main.branch!, main.upstream!),
      detail: parts.join(' · '),
      leading: SbIcon('branch-sm', size: 16, color: c.textMuted),
      trailing: trailing,
      chevron: p != null,
      onTap: p != null ? onOpen : null,
    );
  }
}

/// The bottom of the screen, under the thumb: Merge into the base, or Resolve with the Sysop; when neither, why.
class _PrimaryBar extends StatelessWidget {
  const _PrimaryBar({required this.view, required this.busy, required this.onMerge, required this.onResolve});

  final WorktreeView view;
  final bool busy;
  final VoidCallback onMerge;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final primary = view.primary;
    final why = view.noMergeReason;
    final String reasonKey = switch (why) {
      NoMergeReason.blocked => switch (view.block) {
        MergeBlockReason.baseMissing => 'baseMissing',
        MergeBlockReason.detachedHead => 'detachedHead',
        MergeBlockReason.baseElsewhere => 'baseElsewhere',
        _ => 'other',
      },
      final r? => r.name,
      null => '',
    };
    return Container(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(top: BorderSide(color: c.separator)),
      ),
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (primary == WorktreePrimary.none)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                l10n.wtNoMergeWhy(reasonKey, view.base),
                key: const Key('wt-no-merge'),
                textAlign: TextAlign.center,
                style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.textMuted),
              ),
            )
          else
            Semantics(
              container: true,
              identifier: primary == WorktreePrimary.merge ? 'worktree.merge' : 'worktree.resolve',
              child: FilledButton.icon(
                key: Key(primary == WorktreePrimary.merge ? 'wt-merge' : 'wt-resolve'),
                onPressed: busy ? null : (primary == WorktreePrimary.merge ? onMerge : onResolve),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  backgroundColor: primary == WorktreePrimary.merge ? c.accentStrong : c.warning,
                  foregroundColor: primary == WorktreePrimary.merge ? c.onAccentStrong : c.background,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  textStyle: SbTheme.sans(fontSize: 16, fontWeight: FontWeight.w600),
                  elevation: 0,
                ),
                icon: busy
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(
                        primary == WorktreePrimary.merge ? Icons.merge_rounded : Icons.auto_fix_high_rounded,
                        size: 20,
                      ),
                label: Text(primary == WorktreePrimary.merge ? l10n.wtMergeInto(view.base) : l10n.wtResolveSysop),
              ),
            ),
        ],
      ),
    );
  }
}

/// A commit, in a sheet: its whole subject, its hash (copied with a tap), who and when.
Future<void> showCommitSheet(BuildContext context, CommitRow commit) => showSbSheet<void>(
  context,
  builder: (sheet, _) {
    final c = SbColors.of(sheet);
    final l10n = sheet.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          key: const Key('wt-commit-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              commit.subject,
              style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
            ),
            const SizedBox(height: 6),
            Text(
              '${commit.sha} · ${commit.author} · ${shortAge(sheet, DateTime.now().difference(commit.time))}',
              style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.textDim),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.wtCommitNote,
              style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.textMuted),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('wt-commit-copy'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: c.accent,
                side: BorderSide(color: c.separatorStrong),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: commit.sha));
                unawaited(HapticFeedback.lightImpact());
                if (!sheet.mounted) return;
                Navigator.of(sheet).pop();
                if (context.mounted) sayBriefly(context, l10n.wtCommitCopied, duration: const Duration(seconds: 2));
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: Text(l10n.wtCommitCopy),
            ),
          ],
        ),
      ),
    );
  },
);

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(8)),
    );
    return ListView(
      key: const Key('wt-skeleton'),
      padding: const EdgeInsets.all(16),
      children: [
        bar(220, 12),
        const SizedBox(height: 12),
        Row(children: [bar(80, 26), const SizedBox(width: 8), bar(80, 26)]),
        const SizedBox(height: 28),
        bar(double.infinity, 120),
        const SizedBox(height: 28),
        bar(double.infinity, 160),
      ],
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.icon, required this.title, this.body, this.onRetry});

  final IconData icon;
  final String title;
  final String? body;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          key: const Key('wt-problem'),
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
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              TextButton(
                key: const Key('wt-retry'),
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: onRetry,
                child: Text(context.l10n.wtRetry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
