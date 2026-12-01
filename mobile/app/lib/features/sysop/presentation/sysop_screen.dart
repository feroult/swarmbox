import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../agent_detail/application/lens_provider.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/domain/sessions.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import '../../pairing/presentation/connect_screen.dart';
import '../application/summary_notes.dart';
import '../application/sysop_home_provider.dart';
import '../application/unread_provider.dart';
import '../domain/sysop_home.dart';
import 'command_words.dart';
import 'new_session_sheet.dart';
import 'sysop_dock.dart';
import 'sysop_head.dart';

/// Home: box header (cube, status, quiet Inbox, `+`, Settings), pinned Sysop multi-agent card, collapsible
/// repositories & worktrees, expandable Shells & Parked sessions with inline `+`, and the
/// inline voice dock.
class SysopScreen extends ConsumerStatefulWidget {
  const SysopScreen({super.key});

  @override
  ConsumerState<SysopScreen> createState() => _SysopScreenState();
}

class _SysopScreenState extends ConsumerState<SysopScreen> {
  final Set<String> _collapsedRepos = {};
  bool _shellsExpanded = false;

  @override
  Widget build(BuildContext context) {
    ref.listen<List<SysopNotice>>(sysopNoticesProvider, (prev, next) {
      if (next.length > (prev?.length ?? 0) && context.mounted) {
        final notice = next.last;
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const Key('sysop-notify-snackbar'),
              content: Text(notice.text),
              duration: const Duration(seconds: 3),
            ),
          );
      }
    });
    final home = ref.watch(sysopHomeProvider);
    if (home == null) {
      return switch (ref.watch(sysopStartProvider)) {
        SysopStart.noBox => const ConnectScreen(home: true),
        SysopStart.loading => const Scaffold(),
        SysopStart.reaching => _Reaching(name: ref.watch(linkedBoxNameProvider) ?? ''),
      };
    }

    final sessions = ref.watch(sessionsProvider);
    final unread = ref.watch(unreadAgentIdsProvider);
    final l10n = context.l10n;
    final shells = sessions?.shells ?? const <AgentCard>[];
    final parked = sessions?.parked ?? const <ParkedRow>[];
    final groups = sessions?.groups ?? const <SessionGroup>[];

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SysopHead(home: home, shellCount: shells.length),
            Expanded(
              child: ListView(
                key: const Key('home-list'),
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
                children: [
                  _SysopPinnedCard(
                    home: home,
                    unreadCount: unread.length,
                    onLongPress: () => _confirmResetSysop(context),
                  ),
                  const SizedBox(height: 6),
                  for (final group in groups) ...[
                    _RepoGroupSection(
                      group: group,
                      collapsed: _collapsedRepos.contains(group.name),
                      unreadIds: unread,
                      pointedId: home.pointed?.agentId,
                      onToggle: () => setState(() {
                        if (!_collapsedRepos.add(group.name)) _collapsedRepos.remove(group.name);
                      }),
                      onAdd: () => showNewSessionSheet(context, initialRepo: group.name),
                      onOpenAgent: (agent) {
                        ref.read(seenSummariesProvider.notifier).markSeen(agent.agentId, agent.summary?.at);
                        openLens(context, agent);
                      },
                      onMergeWorktree: (w) => _mergeWorktree(context, w),
                    ),
                  ],
                  if (shells.isNotEmpty || parked.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _SecondaryRow(
                      shellCount: shells.length,
                      parkedCount: parked.length,
                      expanded: _shellsExpanded,
                      onToggle: () => setState(() => _shellsExpanded = !_shellsExpanded),
                      onNewShell: () => showNewSessionSheet(context, initialKind: 'shell'),
                    ),
                    if (_shellsExpanded) ...[
                      const SizedBox(height: 6),
                      for (final s in shells) ...[
                        _ShellRow(shell: s, onTap: () => openLens(context, s)),
                        const SizedBox(height: 6),
                      ],
                      for (final p in parked) ...[
                        _ParkedSessionRow(parked: p, onWake: () => _wakeParked(context, p)),
                        const SizedBox(height: 6),
                      ],
                    ],
                  ],
                ],
              ),
            ),
            SysopDock(
              placeholder: home.goalLive ? l10n.dockSteer : l10n.dockTell,
              targetPlaceholder: home.goalLive ? l10n.dockSteer : l10n.dockTellTarget,
              target: home.pointed,
              onClearTarget: () => ref.read(pointedAgentProvider.notifier).clear(),
              showStop: home.goalLive,
              speakWithLabel: !home.goalLive,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _mergeWorktree(BuildContext context, WorktreeRow w) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref.read(sysopCommandsProvider).mergeWorktree(w.worktreeId);
      if (!context.mounted) return;
      if (result.conflict) {
        final escalate = await showDialog<bool>(
          context: context,
          builder: (dialog) {
            final c = SbColors.of(dialog);
            final fileList = result.files.isEmpty ? '' : '\n\n${result.files.join('\n')}';
            return AlertDialog(
              key: const Key('merge-conflict-dialog'),
              backgroundColor: c.surfaceRaised,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Text(
                'Merge conflict',
                style: SbTheme.sans(fontSize: 17, fontWeight: FontWeight.w600, color: c.text),
              ),
              content: Text(
                '${w.branch} → ${w.base} has conflicts and was left clean.$fileList',
                style: SbTheme.sans(fontSize: 14, color: c.textMuted),
              ),
              actions: [
                TextButton(
                  key: const Key('merge-conflict-cancel'),
                  onPressed: () => Navigator.of(dialog).pop(false),
                  child: Text(dialog.l10n.cancel),
                ),
                FilledButton(
                  key: const Key('merge-conflict-escalate'),
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: const Text('Resolve with Sysop'),
                ),
              ],
            );
          },
        );
        if (escalate == true && context.mounted) {
          final filesHint = result.files.isEmpty ? '' : ' (conflicts: ${result.files.join(', ')})';
          await _askSysop(context, 'Resolve merge conflict for ${w.branch} into ${w.base}$filesHint');
        }
        return;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Merged ${w.branch} into ${w.base}'), duration: const Duration(seconds: 2)),
        );
    } on CommandFailure catch (f) {
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
    }
  }

  Future<void> _wakeParked(BuildContext context, ParkedRow p) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(sysopCommandsProvider).wakeParked(p.pinId);
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Woke ${p.title}'), duration: const Duration(seconds: 2)));
    } on CommandFailure catch (f) {
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
    }
  }

  Future<void> _confirmResetSysop(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) {
        final c = SbColors.of(dialog);
        return AlertDialog(
          key: const Key('sysop-reset-dialog'),
          backgroundColor: c.surfaceRaised,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(
            'New Sysop conversation?',
            style: SbTheme.sans(fontSize: 17, fontWeight: FontWeight.w600, color: c.text),
          ),
          content: Text(
            'Starts a fresh Sysop session. Running agents stay open.',
            style: SbTheme.sans(fontSize: 14, color: c.textMuted),
          ),
          actions: [
            TextButton(
              key: const Key('sysop-reset-cancel'),
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(dialog.l10n.cancel),
            ),
            FilledButton(
              key: const Key('sysop-reset-confirm'),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('New conversation'),
            ),
          ],
        );
      },
    );
    if (sure != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(sysopCommandsProvider).resetSysop();
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Started new Sysop conversation'), duration: Duration(seconds: 2)));
    } on CommandFailure catch (f) {
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
    }
  }

  Future<void> _askSysop(BuildContext context, String text) async {
    try {
      await ref.read(sysopCommandsProvider).sendGoal(text);
      if (context.mounted) unawaited(context.push(Routes.sysopChat));
    } on CommandFailure {
      if (context.mounted) unawaited(context.push(Routes.sysopChat));
    }
  }
}

/// Pinned Sysop card at the top of Home: opens the full-screen Sysop multi-agent conversation.
class _SysopPinnedCard extends ConsumerWidget {
  const _SysopPinnedCard({required this.home, required this.unreadCount, this.onLongPress});

  final SysopHome home;
  final int unreadCount;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final since = ref.watch(elapsedProvider(home.lastActivity));
    final briefing = ref.watch(briefingProvider).value;
    final doneCount = home.agents.where((a) => a.status == AgentStatus.done).length;
    final sentence = home.sysopSentence != null && home.sysopSentence!.isNotEmpty ? home.sysopSentence : null;
    final headline = briefing != null && briefing.headline.isNotEmpty ? briefing.headline : null;
    final summary =
        sentence ??
        headline ??
        (home.needsYouCount > 0
            ? l10n.sysopNeedsAttention(home.needsYouCount)
            : l10n.sysopMultiAgentSummary(home.busy, doneCount));

    return InkWell(
      key: const Key('sysop-pinned-card'),
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push(Routes.sysopChat),
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.accent.withValues(alpha: 0.14), SbBrand.agentCyan.withValues(alpha: 0.06)],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.accent.withValues(alpha: 0.28)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SbSpriteWell(sprite: 'sysop'),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        l10n.turnSysop,
                        style: SbTheme.sans(fontSize: 14.5, fontWeight: FontWeight.w700, color: c.text),
                      ),
                      if (unreadCount > 0) ...[
                        const SizedBox(width: 7),
                        Container(
                          key: const Key('unread-badge'),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                          decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(99)),
                          child: Text(
                            l10n.newUpdatesCount(unreadCount),
                            style: SbTheme.sans(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.background),
                          ),
                        ),
                      ],
                      const Spacer(),
                      // .ag-meta: how long ago the sysop last said or heard something.
                      if (since != null)
                        Text(
                          _age(context, since),
                          key: const Key('sysop-card-age'),
                          style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w600, color: c.textDim),
                        )
                      else
                        SbIcon('chev-right', size: 13, color: c.textDim),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.sans(fontSize: 12.5, height: 1.4, color: c.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RepoGroupSection extends ConsumerWidget {
  const _RepoGroupSection({
    required this.group,
    required this.collapsed,
    required this.unreadIds,
    required this.pointedId,
    required this.onToggle,
    required this.onAdd,
    required this.onOpenAgent,
    required this.onMergeWorktree,
  });

  final SessionGroup group;
  final bool collapsed;
  final Set<String> unreadIds;
  final String? pointedId;
  final VoidCallback onToggle;
  final VoidCallback onAdd;
  final ValueChanged<AgentCard> onOpenAgent;
  final ValueChanged<WorktreeRow> onMergeWorktree;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onToggle,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      children: [
                        Text(collapsed ? '▸' : '▾', style: SbTheme.mono(fontSize: 11, color: c.textDim)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            group.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.mono(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textMuted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (group.context != null)
                          Text(
                            switch (group.context!) {
                              RepoContextMark.ready =>
                                group.contextAge == null ? 'ctx' : 'ctx ${_age(context, group.contextAge!)}',
                              final m => 'ctx ${l10n.repoContext(m.name)}',
                            },
                            style: SbTheme.mono(
                              fontSize: 10.5,
                              color: switch (group.context!) {
                                RepoContextMark.ready => c.success,
                                RepoContextMark.writing => c.accentBright,
                                RepoContextMark.stuck || RepoContextMark.failed => c.warning,
                              },
                            ),
                          ),
                        if (group.ahead != null && group.ahead! > 0) ...[
                          const SizedBox(width: 6),
                          Text('↑${group.ahead}', style: SbTheme.mono(fontSize: 10.5, color: c.textDim)),
                        ],
                        const SizedBox(width: 6),
                        Text('${group.rows.length}', style: SbTheme.mono(fontSize: 10.5, color: c.textDim)),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.newAgent,
                constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                padding: EdgeInsets.zero,
                onPressed: onAdd,
                icon: SbIcon('plus', size: 14, color: c.textDim),
              ),
            ],
          ),
        ),
        if (!collapsed) ...[
          for (final row in group.rows) ...[
            _AgentHomeRow(
              row: row,
              unread: unreadIds.contains(row.card.agentId),
              pointed: pointedId == row.card.agentId,
              onTap: () => onOpenAgent(row.card),
              onPoint: () => togglePoint(ref, row.card, pointedId: pointedId),
              onLongPress: () => showAgentActions(context, ref, row.card, pointedId: pointedId),
            ),
            const SizedBox(height: 7),
          ],
          for (final w in group.worktrees) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: c.separatorStrong),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.worktreeWaits(w.branch, w.base, w.ahead),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 11, color: c.textMuted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: Key('merge-${w.worktreeId}'),
                    onPressed: () => onMergeWorktree(w),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      backgroundColor: c.accentBg,
                      foregroundColor: c.accent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                    ),
                    child: Text(l10n.merge, style: SbTheme.sans(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 7),
          ],
        ],
      ],
    );
  }
}

String _age(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inMinutes < 1) return l10n.age('now', 0);
  if (d.inHours < 1) return l10n.age('m', d.inMinutes);
  if (d.inDays < 1) return l10n.age('h', d.inHours);
  return l10n.age('d', d.inDays);
}

class _AgentHomeRow extends StatelessWidget {
  const _AgentHomeRow({
    required this.row,
    required this.unread,
    required this.pointed,
    required this.onTap,
    required this.onPoint,
    required this.onLongPress,
  });

  final SessionRow row;
  final bool unread;
  final bool pointed;
  final VoidCallback onTap;
  final VoidCallback onPoint;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final a = row.card;
    final blocked = a.status == AgentStatus.blocked;
    final statusColor = switch (a.status) {
      AgentStatus.working => c.accentBright,
      AgentStatus.blocked => c.warning,
      AgentStatus.done => c.success,
      AgentStatus.error => c.danger,
      AgentStatus.idle || AgentStatus.unknown => c.textDim,
    };

    final l10n = context.l10n;
    return Semantics(
      button: true,
      label: a.semanticsLabel(context),
      customSemanticsActions: {CustomSemanticsAction(label: l10n.pointAt): onPoint},
      child: InkWell(
        key: Key('home-agent-${a.agentId}'),
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: blocked ? c.warning.withValues(alpha: 0.08) : c.surfaceRaised,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: blocked
                  ? c.warning.withValues(alpha: 0.35)
                  : pointed
                  ? c.accent.withValues(alpha: 0.4)
                  : c.separator,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SbSpriteWell(sprite: a.sprite, dot: a.dot),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // The title and its unread dot take what is left; the state stays at the right edge.
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  a.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600, color: c.text),
                                ),
                              ),
                              if (unread) ...[
                                const SizedBox(width: 6),
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          a.statusText(context),
                          style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w600, color: statusColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      row.detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.sans(fontSize: 12.5, height: 1.4, color: c.textMuted),
                    ),
                    if (a.branch != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (row.inWorktree) ...[
                            SbIcon('branch-sm', size: 11, color: c.textDim),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              row.inWorktree && a.base != null ? l10n.branchToBase(a.branch!, a.base!) : a.branch!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (a.status == AgentStatus.working && a.progress != null) ...[
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: SizedBox(
                          height: 2.5,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColoredBox(color: c.surfaceHover),
                              FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: (a.progress!.clamp(0, 100)) / 100,
                                child: ColoredBox(color: SbSpriteWell.accentOf(a.sprite)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecondaryRow extends StatelessWidget {
  const _SecondaryRow({
    required this.shellCount,
    required this.parkedCount,
    required this.expanded,
    required this.onToggle,
    required this.onNewShell,
  });

  final int shellCount;
  final int parkedCount;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onNewShell;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            key: const Key('toggle-shells'),
            borderRadius: BorderRadius.circular(12),
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.separator),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.shellsAndParked(shellCount, parkedCount),
                      style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w600, color: c.textMuted),
                    ),
                  ),
                  Text(expanded ? '⌃' : '⌄', style: SbTheme.mono(fontSize: 12, color: c.textDim)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          key: const Key('to-new-shell'),
          tooltip: l10n.newShellTitle,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
              side: BorderSide(color: c.separator),
            ),
          ),
          onPressed: onNewShell,
          icon: SbIcon('plus', size: 15, color: c.textMuted),
        ),
      ],
    );
  }
}

class _ShellRow extends StatelessWidget {
  const _ShellRow({required this.shell, required this.onTap});

  final AgentCard shell;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return InkWell(
      key: Key('home-shell-${shell.agentId}'),
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: c.separator),
        ),
        child: Row(
          children: [
            const SbSpriteWell(sprite: 'shell', size: 30, spriteSize: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shell.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.sans(fontSize: 13, fontWeight: FontWeight.w600, color: c.text),
                  ),
                  if (shell.message != null)
                    Text(
                      shell.message!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(context.l10n.shellLabel, style: SbTheme.mono(fontSize: 10.5, color: c.textDim)),
          ],
        ),
      ),
    );
  }
}

class _ParkedSessionRow extends StatelessWidget {
  const _ParkedSessionRow({required this.parked, required this.onWake});

  final ParkedRow parked;
  final VoidCallback onWake;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        children: [
          SbSpriteWell(sprite: parked.sprite, size: 30, spriteSize: 16, dimmed: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  parked.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.sans(fontSize: 13, fontWeight: FontWeight.w600, color: c.textMuted),
                ),
                Text(
                  l10n.parkedPlace(parked.place, parked.continues ? 'yes' : 'no'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: Key('wake-${parked.pinId}'),
            onPressed: onWake,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              backgroundColor: c.accentBg,
              foregroundColor: c.accent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            ),
            child: Text(l10n.wake, style: SbTheme.sans(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// A box linked, its first state on its way: the animated cube assembling, and its name.
class _Reaching extends StatelessWidget {
  const _Reaching({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SbSwarmCube(size: 160),
                const SizedBox(height: 24),
                Text(
                  context.l10n.reachingBox(name),
                  key: const Key('reaching'),
                  textAlign: TextAlign.center,
                  style: SbTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: c.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
