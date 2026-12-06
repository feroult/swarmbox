import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../admin/application/admin_provider.dart';
import '../../agent_detail/application/lens_provider.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/domain/sessions.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import '../../agents/presentation/card_status.dart';
import '../../agents/presentation/parked_actions.dart';
import '../../agents/presentation/repo_sheet.dart';
import '../../common/presentation/two_pane.dart';
import '../../onboarding/application/onboarding_provider.dart';
import '../../onboarding/presentation/context_tips.dart';
import '../../onboarding/presentation/demo_capsule.dart';
import '../../onboarding/presentation/welcome_screen.dart';
import '../../pairing/presentation/connect_screen.dart';
import '../../worktrees/application/worktree_provider.dart';
import '../application/link_banner_provider.dart';
import '../application/refresh.dart';
import '../application/summary_notes.dart';
import '../application/sysop_home_provider.dart';
import '../application/tab_refs_provider.dart';
import '../application/unread_provider.dart';
import '../domain/link_banner.dart';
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
    ref.read(refTabsProvider); // from home on, the app remembers the tabs it shows: a reply may name one once closed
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
        // The first run shows the welcome before Connect (nothing until this device's state is read).
        SysopStart.noBox => switch (ref.watch(welcomeDueProvider)) {
          null => const Scaffold(),
          true => const WelcomeScreen(),
          false => const ConnectScreen(home: true),
        },
        SysopStart.loading => const _HomeSkeleton(),
        SysopStart.reaching => _Reaching(name: ref.watch(linkedBoxNameProvider) ?? ''),
      };
    }

    final sessions = ref.watch(sessionsProvider);
    final unread = ref.watch(unreadAgentIdsProvider);
    final l10n = context.l10n;
    final shells = sessions?.shells ?? const <AgentCard>[];
    final parked = sessions?.parked ?? const <ParkedRow>[];
    final groups = sessions?.groups ?? const <SessionGroup>[];
    final empty = groups.isEmpty && shells.isEmpty && parked.isEmpty;
    final banner = ref.watch(linkBannerProvider);
    // A phone on its side: the demo's way back to Connect scrolls with the list instead of standing above the dock.
    final landscape = context.isPhoneLandscape;

    return Scaffold(
      body: AdaptiveSafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SysopHead(home: home, shellCount: shells.length, alsoWaiting: ref.watch(trustRequestsProvider).length),
            _LinkBannerView(banner: banner, lastLive: home.lastLive),
            Expanded(
              // Pull down: the link tries again now and reads the box afresh (§0.5: pull to refresh, with a haptic).
              child: RefreshIndicator.adaptive(
                key: const Key('home-refresh'),
                onRefresh: () {
                  ref.read(hapticsProvider).medium();
                  return ref.read(homeRefreshProvider)();
                },
                color: SbColors.of(context).accent,
                // Lost, the list is the box's last word: dimmed a little, still there to read.
                child: AnimatedOpacity(
                  key: const Key('home-stale'),
                  opacity: banner.offline ? 0.62 : 1,
                  duration: const Duration(milliseconds: 250),
                  child: ListView(
                    key: const Key('home-list'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: [
                      _SysopPinnedCard(
                        home: home,
                        unreadCount: unread.length,
                        onLongPress: () => _confirmResetSysop(context),
                      ),
                      if (empty)
                        SbEmptyState(
                          key: const Key('home-empty'),
                          title: l10n.homeStateEmptyTitle,
                          body: l10n.homeStateEmptyBody,
                          actions: [
                            FilledButton(
                              key: const Key('home-empty-new'),
                              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                              onPressed: () => showNewSessionSheet(context),
                              child: Text(l10n.newSessionTitle),
                            ),
                            OutlinedButton(
                              key: const Key('home-empty-ask'),
                              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                              onPressed: () => openDetail(context, Routes.sysopChat),
                              child: Text(l10n.homeStateAskSysop),
                            ),
                          ],
                        ),
                      if (groups.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _ZoneLabel(label: l10n.workspacesLabel),
                        if (groups.any((g) => g.rows.isNotEmpty)) const HoldToPointTip(),
                      ],
                      for (final group in groups) ...[
                        _RepoGroupSection(
                          group: group,
                          collapsed: _collapsedRepos.contains(group.name),
                          unreadIds: unread,
                          pointedId: home.pointed?.agentId,
                          onToggle: () => setState(() {
                            if (!_collapsedRepos.add(group.name)) _collapsedRepos.remove(group.name);
                          }),
                          onOpen: () => showRepoSheet(
                            context,
                            ref,
                            group,
                            onNewAgent: () => showNewSessionSheet(context, initialRepo: group.name),
                          ),
                          onAdd: () => showNewSessionSheet(context, initialRepo: group.name),
                          onOpenAgent: (agent) {
                            ref.read(seenSummariesProvider.notifier).markSeen(agent.agentId, agent.summary?.at);
                            openLens(context, agent);
                          },
                          onMergeWorktree: (w) => _mergeWorktree(context, w),
                        ),
                      ],
                      if (shells.isNotEmpty || parked.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _SecondaryRow(
                          shellCount: shells.length,
                          parkedCount: parked.length,
                          expanded: _shellsExpanded,
                          onToggle: () => setState(() => _shellsExpanded = !_shellsExpanded),
                          onNewShell: () => showNewSessionSheet(context, initialKind: 'shell'),
                        ),
                        if (_shellsExpanded) ...[
                          const SizedBox(height: 8),
                          for (final s in shells) ...[
                            _ShellRow(
                              shell: s,
                              selected: paneShows(context, Routes.lens(s.agentId)),
                              onTap: () => openLens(context, s),
                            ),
                            const SizedBox(height: 8),
                          ],
                          for (final p in parked) ...[
                            _ParkedSessionRow(parked: p, onWake: () => _wakeParked(context, p)),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ],
                      if (landscape) const DemoCapsule(),
                    ],
                  ),
                ),
              ),
            ),
            if (!landscape) const DemoCapsule(), // in the demo only: back to Connect
            // In two panes the conversation on the right has this same dock: one is enough.
            if (!paneShows(context, Routes.sysopChat))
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
        final fileList = result.files.isEmpty ? '' : '\n\n${result.files.join('\n')}';
        final escalate = await showConfirm(
          context,
          key: const Key('merge-conflict-dialog'),
          title: context.l10n.mergeConflictTitle,
          body: '${context.l10n.mergeConflictBody(w.branch, w.base)}$fileList',
          confirmLabel: context.l10n.mergeConflictEscalate,
          confirmKey: const Key('merge-conflict-escalate'),
          cancelKey: const Key('merge-conflict-cancel'),
        );
        if (escalate && context.mounted) {
          // A goal for the sysop, in the app's language: the sysop answers in it.
          final l10n = context.l10n;
          final goal = result.files.isEmpty
              ? l10n.mergeConflictGoal(w.branch, w.base)
              : l10n.mergeConflictGoalFiles(w.branch, w.base, result.files.join(', '));
          await _askSysop(context, goal);
        }
        return;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.mergedInto(w.branch, w.base)), duration: const Duration(seconds: 2)),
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
        ..showSnackBar(SnackBar(content: Text(context.l10n.wokeParked(p.title)), duration: const Duration(seconds: 2)));
    } on CommandFailure catch (f) {
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
    }
  }

  Future<void> _confirmResetSysop(BuildContext context) async {
    final sure = await showConfirm(
      context,
      key: const Key('sysop-reset-dialog'),
      title: context.l10n.sysopResetTitle,
      body: context.l10n.sysopResetBody,
      confirmLabel: context.l10n.sysopResetConfirm,
      destructive: true,
      confirmKey: const Key('sysop-reset-confirm'),
      cancelKey: const Key('sysop-reset-cancel'),
    );
    if (!sure || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(sysopCommandsProvider).resetSysop();
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.sysopResetDone), duration: const Duration(seconds: 2)));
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
      if (context.mounted) openDetail(context, Routes.sysopChat);
    } on CommandFailure {
      if (context.mounted) openDetail(context, Routes.sysopChat);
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

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final operatorTone = isDark ? SbBrand.agentCyan : c.accent;
    final selected = paneShows(context, Routes.sysopChat); // the conversation is open on the right (two panes)
    return Semantics(
      selected: isTwoPane(context) ? selected : null,
      child: InkWell(
        key: const Key('sysop-pinned-card'),
        borderRadius: BorderRadius.circular(18),
        onTap: () => openDetail(context, Routes.sysopChat),
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                c.accent.withValues(alpha: selected ? 0.24 : (isDark ? 0.16 : 0.10)),
                SbBrand.agentCyan.withValues(alpha: isDark ? 0.08 : 0.06),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? c.accent
                  : isDark
                  ? SbBrand.agentCyan.withValues(alpha: 0.30)
                  : c.accent.withValues(alpha: 0.28),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SbSpriteWell(sprite: 'sysop', size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(color: operatorTone, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l10n.operatorWatching(home.agents.length),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SbTheme.mono(
                                  fontSize: 9.5,
                                  height: 14 / 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: operatorTone,
                                ).copyWith(letterSpacing: 0.9),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            // The name and its badge together, as wide as they are; the age at the card's end (a
                            // Flexible beside a Spacer split the room and left the age floating mid-card, §2 flaw 3).
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      l10n.turnSysop,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SbTheme.sans(
                                        fontSize: 15.5,
                                        height: 20 / 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: c.text,
                                      ),
                                    ),
                                  ),
                                  if (unreadCount > 0) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      key: const Key('unread-badge'),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: c.accent,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        l10n.newUpdatesCount(unreadCount),
                                        style: SbTheme.sans(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: c.background,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            // .ag-meta: how long ago the sysop last said or heard something.
                            if (since != null) ...[
                              const SizedBox(width: 6),
                              Text(
                                _age(context, since),
                                key: const Key('sysop-card-age'),
                                style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w600, color: c.textDim),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.text),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.separator)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.autonomyLine(l10n.autonomyName(home.autonomy.name)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SbTheme.mono(fontSize: 10.5, color: c.textMuted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // The link as wide as its words; the autonomy line takes the rest (longer in Portuguese).
                    Text(
                      l10n.openConversation,
                      maxLines: 1,
                      style: SbTheme.mono(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.accent),
                    ),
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

class _ZoneLabel extends StatelessWidget {
  const _ZoneLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Row(
      children: [
        Text(
          label,
          style: SbTheme.mono(
            fontSize: 10,
            height: 14 / 10,
            fontWeight: FontWeight.w700,
            color: c.textDim,
          ).copyWith(letterSpacing: 1.0),
        ),
        const SizedBox(width: 10),
        Expanded(child: Divider(height: 1, color: c.separator)),
      ],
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
    required this.onOpen,
    required this.onAdd,
    required this.onOpenAgent,
    required this.onMergeWorktree,
  });

  final SessionGroup group;
  final bool collapsed;
  final Set<String> unreadIds;
  final String? pointedId;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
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
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            children: [
              Expanded(
                // A tap on the head opens the repository's sheet; the chevron on the right folds the group.
                child: Semantics(
                  container: true,
                  button: true,
                  label: repoHeadSentence(context, group),
                  hint: l10n.repoHeadHint,
                  onTap: onOpen,
                  excludeSemantics: true,
                  child: InkWell(
                    key: Key('group-${group.name}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: onOpen,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            group.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.mono(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textMuted),
                          ),
                          if (repoContextWord(context, group) case final word?)
                            _HeadCount(
                              key: Key('group-context-${group.name}'),
                              icon: SbIcon('book-sm', size: 11, color: _contextTone(c, group.context!)),
                              text: word,
                              color: _contextTone(c, group.context!),
                            ),
                          if ((group.ahead ?? 0) > 0)
                            _HeadCount(
                              icon: Icon(Icons.arrow_upward_rounded, size: 12, color: c.textMuted),
                              text: l10n.repoHeadToPush(group.ahead!),
                              color: c.textMuted,
                            ),
                          if ((group.uncommitted ?? 0) > 0)
                            _HeadCount(
                              icon: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(color: c.warning, shape: BoxShape.circle),
                              ),
                              text: l10n.repoHeadChanged(group.uncommitted!),
                              color: c.warning,
                            ),
                          // Folded, the head says what it hides.
                          if (collapsed) _HeadCount(text: l10n.repoHeadAgents(group.rows.length), color: c.textDim),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('add-${group.name}'),
                tooltip: l10n.newAgent,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded),
                onPressed: onAdd,
                icon: SbIcon('plus', size: 14, color: c.textDim),
              ),
              Semantics(
                button: true,
                expanded: !collapsed,
                label: l10n.repoFold(group.name),
                onTap: onToggle,
                excludeSemantics: true,
                child: IconButton(
                  key: Key('fold-${group.name}'),
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded),
                  onPressed: onToggle,
                  icon: AnimatedRotation(
                    turns: collapsed ? -0.25 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: SbIcon('chev-down', size: 16, color: c.textDim),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!collapsed) ...[
          for (final row in group.rows) ...[
            AgentSwipeActions(
              agent: row.card,
              pointedId: pointedId,
              child: _AgentHomeRow(
                row: row,
                unread: unreadIds.contains(row.card.agentId),
                pointed: pointedId == row.card.agentId,
                selected: paneShows(context, Routes.lens(row.card.agentId)),
                onTap: () => onOpenAgent(row.card),
                onPoint: () => togglePoint(ref, row.card, pointedId: pointedId),
                onLongPress: () => showAgentActions(context, ref, row.card, pointedId: pointedId),
              ),
            ),
            const SizedBox(height: 8),
          ],
          for (final w in group.worktrees) ...[
            RepaintBoundary(
              child: _WorktreeRowTap(
                worktree: w,
                child: Container(
                  // No vertical padding: Merge's 48 px tap target fills the line, as tall as before.
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.separatorStrong),
                  ),
                  child: Row(
                    children: [
                      SbIcon('branch-sm', size: 12, color: c.textDim),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          w.work == null
                              ? l10n.worktreeWaits(w.branch, w.base, w.ahead)
                              : l10n.branchToBase(w.branch, w.base),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(fontSize: 11, color: c.textMuted),
                        ),
                      ),
                      // Where its work stands, with an icon and a word (the work axis).
                      if (w.work case final work?) ...[
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width / 3),
                          child: CardStateChip(
                            key: Key('work-${w.worktreeId}'),
                            state: work.stateIcon,
                            text: work.text(context),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      TextButton(
                        key: Key('merge-${w.worktreeId}'),
                        onPressed: () => onMergeWorktree(w),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.padded,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          backgroundColor: c.accentBg,
                          foregroundColor: c.accent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: Text(l10n.merge, style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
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

Color _contextTone(SbColors c, RepoContextMark mark) => switch (mark) {
  RepoContextMark.ready => c.success,
  RepoContextMark.writing => c.accentBright,
  RepoContextMark.stuck || RepoContextMark.failed => c.warning,
};

/// One of a repository head's counts: an icon and its words, in the count's colour.
class _HeadCount extends StatelessWidget {
  const _HeadCount({super.key, this.icon, required this.text, required this.color});

  final Widget? icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) ...[icon!, const SizedBox(width: 4)],
      Text(text, style: SbTheme.mono(fontSize: 10.5, color: color)),
    ],
  );
}

class _AgentHomeRow extends StatelessWidget {
  const _AgentHomeRow({
    required this.row,
    required this.unread,
    required this.pointed,
    this.selected = false,
    required this.onTap,
    required this.onPoint,
    required this.onLongPress,
  });

  final SessionRow row;
  final bool unread;
  final bool pointed;

  /// Its Lens is open on the right (two panes).
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onPoint;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final a = row.card;
    final blocked = a.status == AgentStatus.blocked;
    final stuck = a.axis == AgentAxis.stuck;
    final pulse = a.axis == AgentAxis.working ? a.pulse : null;
    final next = a.nextStepText(context);
    final background = a.backgroundText(context);
    final work = a.work;

    final l10n = context.l10n;
    final cardBg = selected
        ? Color.alphaBlend(c.accent.withValues(alpha: 0.12), c.surfaceRaised)
        : blocked
        ? Color.alphaBlend(c.warning.withValues(alpha: 0.08), c.background)
        : c.surfaceRaised;
    final borderColor = selected
        ? c.accent
        : blocked
        ? c.warning.withValues(alpha: 0.35)
        : pointed
        ? c.accent.withValues(alpha: 0.45)
        : c.separator;
    final shownProgress = a.shownProgress;
    final showProgress = a.status == AgentStatus.working && shownProgress != null;

    // Its own layer: a live pulse or progress repaints the card alone.
    return RepaintBoundary(
      child: Semantics(
        button: true,
        selected: isTwoPane(context) ? selected : null,
        label: a.semanticsLabel(context),
        // The card is one node to a screen reader: its next step and the stuck explanation are its actions.
        customSemanticsActions: {
          CustomSemanticsAction(label: l10n.pointAt): onPoint,
          if (next != null) CustomSemanticsAction(label: next): onTap,
          if (stuck) CustomSemanticsAction(label: l10n.cardStuckTitle): () => showStuckSheet(context, a, onOpen: onTap),
        },
        child: InkWell(
          key: Key('home-agent-${a.agentId}'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 102),
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SbSpriteWell(sprite: a.sprite, size: 44, dot: a.dot, ringColor: cardBg),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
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
                                                style: SbTheme.sans(
                                                  fontSize: 14.5,
                                                  height: 20 / 14.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: c.text,
                                                ),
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
                                      const SizedBox(width: 8),
                                      // The agent axis: its icon and its word; stuck? explains itself in a sheet.
                                      // At most a third of the screen: at large text its word ends in … before the title.
                                      ConstrainedBox(
                                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width / 3),
                                        child: CardStateChip(
                                          key: Key('home-state-${a.agentId}'),
                                          state: a.stateIcon,
                                          text: a.statusText(context),
                                          bold: true,
                                          hint: stuck ? l10n.cardStuckHint : null,
                                          onTap: stuck ? () => showStuckSheet(context, a, onOpen: onTap) : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  // While it works, what it does this second (its live pulse) slides in over its line.
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 250),
                                    switchInCurve: Curves.easeOut,
                                    transitionBuilder: (child, animation) => FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0, 0.3),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    ),
                                    layoutBuilder: (current, previous) =>
                                        Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                                    child: pulse != null
                                        ? Text(
                                            pulse.label,
                                            key: ValueKey('pulse-${pulse.label}'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.accentBright),
                                          )
                                        : Text(
                                            row.detail,
                                            key: const ValueKey('detail'),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: SbTheme.sans(fontSize: 12.5, height: 18 / 12.5, color: c.textMuted),
                                          ),
                                  ),
                                  if (background != null || work != null) ...[
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 2,
                                      children: [
                                        if (background != null)
                                          CardStateChip(state: SbState.background, text: background),
                                        if (work != null)
                                          CardStateChip(state: work.stateIcon, text: work.text(context)),
                                      ],
                                    ),
                                  ],
                                  if (a.branch != null || row.context != null) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        if (a.branch != null) ...[
                                          SbIcon('branch-sm', size: 11, color: c.textDim),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              row.inWorktree && a.base != null
                                                  ? l10n.branchToBase(a.branch!, a.base!)
                                                  : a.branch!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: c.textDim),
                                            ),
                                          ),
                                        ] else
                                          const Spacer(),
                                        if (row.context != null) ...[
                                          const SizedBox(width: 8),
                                          _ContextBadge(contextMark: row.context!),
                                        ],
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showProgress)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 3,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColoredBox(color: c.surfaceHover),
                              FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: (shownProgress.clamp(0, 100)) / 100,
                                child: ColoredBox(color: SbSpriteWell.accentOf(a.sprite)),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (next != null)
                  CardNextStep(
                    key: Key('home-next-${a.agentId}'),
                    text: next,
                    tone: SbStateIcon.toneOf(c, a.nextStep == NextStep.resolve ? SbState.conflict : a.stateIcon),
                    onTap: onTap,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ContextBadge extends StatelessWidget {
  const _ContextBadge({required this.contextMark});

  final RowContext contextMark;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final ready = contextMark == RowContext.ready;
    final tone = ready ? c.success : c.warning;
    final text = context.l10n.rowContext(contextMark.name);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SbIcon('book-sm', size: 11, color: tone),
        if (text.isNotEmpty) ...[
          const SizedBox(width: 4),
          Text(
            text,
            style: SbTheme.mono(fontSize: 10, height: 14 / 10, color: tone),
          ),
        ],
      ],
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
          // One button for the whole row, with its state: a tap anywhere on it, or a screen reader's activate, opens it.
          child: Semantics(
            key: const Key('toggle-shells-semantics'),
            container: true,
            button: true,
            expanded: expanded,
            label: l10n.shellsAndParked(shellCount, parkedCount),
            onTap: onToggle,
            excludeSemantics: true,
            child: InkWell(
              key: const Key('toggle-shells'),
              borderRadius: BorderRadius.circular(12),
              onTap: onToggle,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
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
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: SbIcon('chev-down', size: 16, color: c.textDim),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          key: const Key('to-new-shell'),
          tooltip: l10n.newShellTitle,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.padded,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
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
  const _ShellRow({required this.shell, this.selected = false, required this.onTap});

  final AgentCard shell;

  /// Its terminal is open on the right (two panes).
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      selected: isTwoPane(context) ? selected : null,
      child: InkWell(
        key: Key('home-shell-${shell.agentId}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Color.alphaBlend(c.accent.withValues(alpha: 0.12), c.surfaceRaised) : c.surfaceRaised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? c.accent : c.separator),
          ),
          child: Row(
            children: [
              const SbSpriteWell(sprite: 'shell', size: 32, spriteSize: 16),
              const SizedBox(width: 12),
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
      ),
    );
  }
}

/// A parked session: a tap on Wake wakes it; a swipe offers Wake (from the start edge) and Forget (from the end), and a
/// long press its context sheet (Wake, Rename, Forget).
class _ParkedSessionRow extends ConsumerWidget {
  const _ParkedSessionRow({required this.parked, required this.onWake});

  final ParkedRow parked;
  final VoidCallback onWake;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final row = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        children: [
          SbSpriteWell(sprite: parked.sprite, size: 32, spriteSize: 16, dimmed: true),
          const SizedBox(width: 12),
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
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.padded,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              backgroundColor: c.accentBg,
              foregroundColor: c.accent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(l10n.wake, style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    return ParkedSwipeActions(
      parked: parked,
      onWake: onWake,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('home-parked-${parked.pinId}'),
          borderRadius: BorderRadius.circular(12),
          onLongPress: () => unawaited(showParkedActions(context, ref, parked, onWake: onWake)),
          child: row,
        ),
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
      body: AdaptiveSafeArea(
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

/// Home before the app knows its box (the paired boxes still being read): the shape of home in quiet, breathing
/// blocks (the head, the sysop's card, a few agents), not a blank screen.
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget card({required double height, required Widget child}) => Container(
      height: height,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      child: child,
    );
    Widget agent(double titleWidth) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: card(
        height: 102,
        child: Row(
          children: [
            const SbSkeleton(width: 44, height: 44, radius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SbSkeleton(width: titleWidth, height: 13),
                  const SizedBox(height: 10),
                  const SbSkeleton(height: 10),
                  const SizedBox(height: 6),
                  const SbSkeleton(width: 120, height: 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      key: const Key('home-skeleton'),
      body: AdaptiveSafeArea(
        child: Semantics(
          label: context.l10n.homeStateLoading,
          liveRegion: true,
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              const Row(
                children: [
                  SbSkeleton.circle(size: 28),
                  SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SbSkeleton(width: 110, height: 15),
                      SizedBox(height: 6),
                      SbSkeleton(width: 170, height: 9),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              card(
                height: 150,
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SbSkeleton(width: 44, height: 44, radius: 12),
                        SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SbSkeleton(width: 90, height: 9),
                            SizedBox(height: 8),
                            SbSkeleton(width: 70, height: 14),
                          ],
                        ),
                      ],
                    ),
                    SizedBox(height: 14),
                    SbSkeleton(height: 11),
                    SizedBox(height: 7),
                    SbSkeleton(width: 200, height: 11),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Align(alignment: Alignment.centerLeft, child: SbSkeleton(width: 96, height: 9)),
              const SizedBox(height: 14),
              agent(150),
              agent(110),
              agent(170),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home's connection banner, under the head (the Studio's `lost → stuck → back`): lost, since when and that the list
/// is the box's last word, with the link trying again (a spinner); after 10 s, what to check and Retry; back, a green
/// "Back online" for 2 s. A screen reader hears each change.
class _LinkBannerView extends ConsumerWidget {
  const _LinkBannerView({required this.banner, required this.lastLive});

  final LinkBanner banner;
  final DateTime? lastLive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final still = MediaQuery.disableAnimationsOf(context);
    final Widget content = switch (banner) {
      LinkBanner.none => const SizedBox(width: double.infinity),
      LinkBanner.back => _bar(
        c,
        key: const Key('link-banner-back'),
        tone: c.success,
        icon: Icon(Icons.check_circle_rounded, size: 18, color: c.success),
        text: l10n.homeStateBack,
      ),
      LinkBanner.lost || LinkBanner.stuck => _bar(
        c,
        key: Key('link-banner-${banner.name}'),
        tone: c.warning,
        icon: banner == LinkBanner.lost && !still
            ? SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator.adaptive(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(c.warning),
                ),
              )
            : Icon(Icons.cloud_off_rounded, size: 18, color: c.warning),
        text: lastLive == null ? l10n.homeStateOffline : l10n.homeStateOfflineSince(lastLive!.toLocal()),
        hint: banner == LinkBanner.stuck ? l10n.homeStateStuck : null,
        action: banner == LinkBanner.stuck
            ? TextButton(
                key: const Key('link-retry'),
                onPressed: () {
                  ref.read(hapticsProvider).light();
                  unawaited(ref.read(linkBannerProvider.notifier).retry());
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(64, 48),
                  foregroundColor: c.warning,
                  textStyle: SbTheme.sans(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                child: Text(l10n.homeStateRetry),
              )
            : null,
      ),
    };
    final announced = Semantics(container: true, liveRegion: banner != LinkBanner.none, child: content);
    if (still) return announced;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: announced,
    );
  }

  Widget _bar(
    SbColors c, {
    required Key key,
    required Color tone,
    required Widget icon,
    required String text,
    String? hint,
    Widget? action,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.fromLTRB(12, 8, action == null ? 12 : 4, 8),
      decoration: BoxDecoration(
        color: Color.alphaBlend(tone.withValues(alpha: 0.12), c.background),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          icon,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: SbTheme.sans(fontSize: 12.5, height: 17 / 12.5, fontWeight: FontWeight.w600, color: c.text),
                ),
                if (hint != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    style: SbTheme.sans(fontSize: 11.5, height: 16 / 11.5, color: c.textMuted),
                  ),
                ],
              ],
            ),
          ),
          ?action,
        ],
      ),
    ),
  );
}

/// A worktree row's tap: its screen (M18), where the box serves a worktree in full; nothing elsewhere (its Merge still
/// works).
class _WorktreeRowTap extends ConsumerWidget {
  const _WorktreeRowTap({required this.worktree, required this.child});

  final WorktreeRow worktree;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(worktreeScreenAvailableProvider)) return child;
    return Semantics(
      button: true,
      hint: context.l10n.wtOpenHint,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('worktree-${worktree.worktreeId}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => unawaited(context.push(Routes.worktree(worktree.worktreeId))),
          child: child,
        ),
      ),
    );
  }
}
