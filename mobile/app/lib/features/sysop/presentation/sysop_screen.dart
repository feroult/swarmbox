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
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../router/routes.dart';
import '../../admin/application/admin_provider.dart';
import '../../agent_detail/application/lens_provider.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/domain/sessions.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import '../../agents/presentation/card_status.dart';
import '../../agents/presentation/held_pulse.dart';
import '../../agents/presentation/parked_actions.dart';
import '../../agents/presentation/repo_sheet.dart';
import '../../agents/presentation/stuck_sheet.dart';
import '../../agents/presentation/worktree_row.dart';
import '../../common/presentation/screen_anchor.dart';
import '../../common/presentation/stale_banner.dart';
import '../../common/presentation/two_pane.dart';
import '../../onboarding/application/onboarding_provider.dart';
import '../../onboarding/presentation/context_tips.dart';
import '../../onboarding/presentation/demo_capsule.dart';
import '../../onboarding/presentation/welcome_screen.dart';
import '../../pairing/presentation/connect_screen.dart';
import '../../search/application/quick_actions_controller.dart';
import '../../search/domain/quick_action.dart';
import '../../search/presentation/home_search_bar.dart';
import '../../voice/application/speak_controller.dart';
import '../../worktrees/application/worktree_provider.dart';
import '../application/link_banner_provider.dart';
import '../application/refresh.dart';
import '../application/summary_notes.dart';
import '../application/sysop_home_provider.dart';
import '../application/tab_refs_provider.dart';
import '../application/unread_provider.dart';
import '../domain/sysop_home.dart';
import 'command_words.dart';
import 'home_skeleton.dart';
import 'inbox_sheet.dart';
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

  /// A phone on its side: the sysop's card opened from its one line.
  bool _sysopOpen = false;

  /// The demo's capsule has left the list's foot for the head (the list scrolled; a phone held upright).
  bool _capsuleInHead = false;

  /// The search field's strip above the list on iOS: its field and the space around it. The list opens scrolled past
  /// it; a pull down shows it, and pulling on refreshes.
  static const _searchStrip = HomeSearchBar.height + 4;

  /// Home's list, which opens scrolled past the search field on iOS (made on the first build, when the look is known).
  ScrollController? _scroll;

  /// ⌘K's hook, as this home registered it (cleared when home goes).
  late final SearchShortcut _searchShortcut;

  @override
  void initState() {
    super.initState();
    _searchShortcut = ref.read(searchShortcutProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchShortcut.set(_openSearch);
    });
  }

  @override
  void dispose() {
    _scroll?.dispose();
    // After the frame: a provider is not changed while the tree is being torn down.
    final shortcut = _searchShortcut;
    final hook = _openSearch;
    scheduleMicrotask(() => shortcut.clear(hook));
    super.dispose();
  }

  /// The search screen, pushed (on the right in two panes); its field has the keyboard.
  void _openSearch() {
    if (!mounted || ref.read(sysopHomeProvider) == null) return;
    openDetail(context, Routes.search);
  }

  /// An app icon quick action (or `/?action=`), done once home shows the box.
  void _runQuickAction(QuickActionKind kind) {
    // A sheet or dialog left open (the app was in the background with one) closes first: the action's own sheet never
    // stacks on another.
    for (final root in [false, true]) {
      Navigator.of(context, rootNavigator: root).popUntil((route) => route is! PopupRoute);
    }
    switch (kind) {
      case QuickActionKind.newSession:
        unawaited(showNewSessionSheet(context));
      case QuickActionKind.inbox:
        unawaited(showInboxSheet(context));
      case QuickActionKind.speak:
        final unable = ref.read(speakUnableProvider);
        if (unable != null) {
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(context.unableWords(unable)), duration: const Duration(seconds: 3)));
        } else {
          unawaited(ref.read(speakProvider.notifier).press(agentHint: ref.read(sysopHomeProvider)?.pointed?.agentId));
        }
    }
  }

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
        SysopStart.loading => const ScreenAnchor(ScreenIds.home, child: HomeSkeleton()),
        SysopStart.reaching => ScreenAnchor(
          ScreenIds.home,
          child: _Reaching(name: ref.watch(linkedBoxNameProvider) ?? ''),
        ),
      };
    }

    if (ref.watch(pendingQuickActionProvider) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final kind = ref.read(pendingQuickActionProvider.notifier).take();
        if (kind != null) _runQuickAction(kind);
      });
    }

    final sessions = ref.watch(sessionsProvider);
    final unread = ref.watch(unreadAgentIdsProvider);
    final l10n = context.l10n;
    final cupertino = isCupertino(context);
    final scroll = _scroll ??= ScrollController(initialScrollOffset: cupertino ? _searchStrip : 0);
    final searchBar = HomeSearchBar(
      onTap: () {
        ref.read(hapticsProvider).selection();
        _openSearch();
      },
    );
    final shells = sessions?.shells ?? const <AgentCard>[];
    final parked = sessions?.parked ?? const <ParkedRow>[];
    final groups = sessions?.groups ?? const <SessionGroup>[];
    final empty = groups.isEmpty && shells.isEmpty && parked.isEmpty;
    final banner = ref.watch(linkBannerProvider);
    // A phone on its side: the demo's way back to Connect scrolls with the list instead of standing above the dock.
    final landscape = context.isPhoneLandscape;
    // On a tablet it sits in the list pane's head; on a phone held upright it floats over the list's foot, which
    // leaves it room so it never covers the last card.
    final twoPane = isTwoPane(context);
    final capsuleFloats = !landscape && !twoPane;
    final capsuleRoom = capsuleFloats && ref.watch(demoCapsuleProvider) ? DemoCapsule.height : 0.0;

    return ScreenAnchor(
      ScreenIds.home,
      child: Scaffold(
        body: AdaptiveSafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SysopHead(
                home: home,
                shellCount: shells.length,
                alsoWaiting: ref.watch(trustRequestsProvider).length,
                onDemo: capsuleFloats && _capsuleInHead
                    ? () {
                        ref.read(hapticsProvider).selection();
                        context.push(Routes.connect);
                      }
                    : null,
              ),
              // Lost: one banner (the head says since when), Retry and Details; the list under it dimmed (M59).
              if (twoPane) const DemoCapsule(),
              const StaleBanner(showSince: false, top: 2),
              Expanded(
                child: DemoCapsuleOverlay(
                  enabled: capsuleFloats,
                  restOffset: cupertino ? _searchStrip : 0,
                  onDocked: (inHead) => setState(() => _capsuleInHead = inHead),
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
                      child: CustomScrollView(
                        key: const Key('home-list'),
                        controller: scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          // Search: on iOS a field above the list, out of sight until pulled down (as in Mail); on
                          // Android a pill in the head, which floats back as soon as the list scrolls up.
                          if (cupertino)
                            SliverToBoxAdapter(
                              child: SizedBox(
                                height: _searchStrip,
                                child: Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 2), child: searchBar),
                              ),
                            )
                          else
                            SliverAppBar(
                              key: const Key('home-search-head'),
                              floating: true,
                              snap: true,
                              primary: false,
                              automaticallyImplyLeading: false,
                              backgroundColor: SbColors.of(context).background,
                              surfaceTintColor: Colors.transparent,
                              elevation: 0,
                              scrolledUnderElevation: 0,
                              toolbarHeight: HomeSearchBar.height + 4,
                              titleSpacing: 16,
                              title: searchBar,
                            ),
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + capsuleRoom),
                            sliver: SliverList.list(
                              children: [
                                // A phone on its side: the card folds to one line (a tap on its chevron opens it in place),
                                // so the short screen shows the first agent too (mobile plan §2 flaw 4).
                                if (landscape && !_sysopOpen)
                                  _SysopLine(
                                    home: home,
                                    unreadCount: unread.length,
                                    onLongPress: () => _confirmResetSysop(context),
                                    onExpand: () => setState(() => _sysopOpen = true),
                                  )
                                else
                                  _FoldableCard(
                                    onCollapse: landscape ? () => setState(() => _sysopOpen = false) : null,
                                    child: _SysopPinnedCard(
                                      home: home,
                                      unreadCount: unread.length,
                                      onLongPress: () => _confirmResetSysop(context),
                                    ),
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
                                  // On its side the screen is too short to teach on: the tip waits for the phone upright.
                                  if (!landscape && groups.any((g) => g.rows.isNotEmpty)) const HoldToPointTip(),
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
                                      ref
                                          .read(seenSummariesProvider.notifier)
                                          .markSeen(agent.agentId, agent.summary?.at);
                                      openLens(context, agent);
                                    },
                                    onMergeWorktree: (w) => _mergeWorktree(context, w),
                                    onResolveWorktree: (w) => _resolveWorktree(context, w),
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
                          // On iOS: room enough below a short list for it to scroll the search field out of sight.
                          if (cupertino)
                            SliverLayoutBuilder(
                              builder: (context, constraints) {
                                final short =
                                    constraints.viewportMainAxisExtent +
                                    _searchStrip -
                                    constraints.precedingScrollExtent;
                                return SliverToBoxAdapter(child: SizedBox(height: short > 0 ? short : 0));
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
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
      ),
    );
  }

  /// Home's Merge: the worktree's screen with its merge sheet open (M18's options), where the box serves it; else a
  /// confirm, then the merge.
  Future<void> _mergeWorktree(BuildContext context, WorktreeRow w) async {
    ref.read(hapticsProvider).light();
    if (ref.read(worktreeScreenAvailableProvider)) {
      unawaited(context.push(Routes.worktree(w.worktreeId, merge: true)));
      return;
    }
    final l10n = context.l10n;
    final sure = await showConfirm(
      context,
      key: const Key('wt-row-merge-confirm'),
      title: l10n.worktreeRowMergeTitle(w.branch, w.base),
      body: l10n.worktreeRowMergeBody(w.ahead, w.base),
      confirmLabel: l10n.worktreeRowMergeOk,
      confirmKey: const Key('wt-row-merge-ok'),
    );
    if (!sure || !context.mounted) return;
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

  /// Home's Resolve: the conflict, handed to the sysop, whose conversation shows its answer.
  Future<void> _resolveWorktree(BuildContext context, WorktreeRow w) async {
    ref.read(hapticsProvider).light();
    await _askSysop(context, context.l10n.mergeConflictGoal(w.branch, w.base));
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

/// The sysop's card opened on a phone on its side: [child] with a chevron at its top end that folds it back to one line.
/// Upright ([onCollapse] null): [child] alone.
class _FoldableCard extends StatelessWidget {
  const _FoldableCard({required this.child, this.onCollapse});

  final Widget child;
  final VoidCallback? onCollapse;

  @override
  Widget build(BuildContext context) {
    if (onCollapse == null) return child;
    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          right: 0,
          child: MergeSemantics(
            child: Semantics(
              button: true,
              label: context.l10n.shortSideSysopCollapse,
              child: IconButton(
                key: const Key('sysop-card-collapse'),
                onPressed: onCollapse,
                icon: Icon(Icons.expand_less_rounded, color: SbColors.of(context).textDim),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The sysop's card as one line, on a phone on its side: the sprite, "Sysop", what it says now and how long ago. A tap
/// opens the conversation, as the card's does; the chevron opens the whole card in place.
class _SysopLine extends ConsumerWidget {
  const _SysopLine({required this.home, required this.unreadCount, required this.onExpand, this.onLongPress});

  final SysopHome home;
  final int unreadCount;
  final VoidCallback onExpand;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final since = ref.watch(elapsedProvider(home.lastActivity));
    final sentence = home.sysopSentence != null && home.sysopSentence!.isNotEmpty ? home.sysopSentence : null;
    final summary =
        sentence ??
        (home.needsYouCount > 0
            ? l10n.sysopNeedsAttention(home.needsYouCount)
            : l10n.operatorWatching(home.agents.length));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: const Key('sysop-line'),
      decoration: BoxDecoration(
        color: c.accent.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? SbBrand.agentCyan.withValues(alpha: 0.30) : c.accent.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            // One sentence for a screen reader, as the whole card's: the line's words, then where a tap goes.
            child: Semantics(
              container: true,
              button: true,
              identifier: 'home.sysop-card',
              label: [
                l10n.turnSysop,
                if (unreadCount > 0) l10n.newUpdatesCount(unreadCount),
                summary,
                if (since != null) _age(context, since),
              ].join(', '),
              hint: l10n.homeSysopCardHint,
              excludeSemantics: true,
              onTap: () => openDetail(context, Routes.sysopChat),
              onLongPress: onLongPress,
              child: InkWell(
                key: const Key('sysop-pinned-card'),
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                onTap: () => openDetail(context, Routes.sysopChat),
                onLongPress: onLongPress,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                  child: Row(
                    children: [
                      const SbSpriteWell(sprite: 'sysop', size: 32),
                      const SizedBox(width: 10),
                      Text(
                        l10n.turnSysop,
                        maxLines: 1,
                        style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w700, color: c.text),
                      ),
                      if (unreadCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          key: const Key('unread-badge'),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                          decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(99)),
                          child: Text(
                            l10n.newUpdatesCount(unreadCount),
                            style: SbTheme.sans(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.background),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textDim),
                        ),
                      ),
                      if (since != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          _age(context, since),
                          style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w600, color: c.textDim),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          MergeSemantics(
            child: Semantics(
              button: true,
              identifier: 'home.sysop-card.expand',
              label: l10n.shortSideSysopExpand,
              child: IconButton(
                key: const Key('sysop-card-expand'),
                onPressed: onExpand,
                icon: Icon(Icons.expand_more_rounded, color: c.textDim),
              ),
            ),
          ),
        ],
      ),
    );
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
      container: true,
      button: true,
      identifier: 'home.sysop-card',
      hint: l10n.homeSysopCardHint,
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
                        // The header: the state dot and a sentence ("Watching 4 agents"), in words a screen reader
                        // says as they are, not an all-caps kicker (mobile plan §2 flaw 52).
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: operatorTone, shape: BoxShape.circle),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l10n.operatorWatching(home.agents.length),
                                key: const Key('sysop-card-watching'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SbTheme.sans(
                                  fontSize: 13,
                                  height: 18 / 13,
                                  fontWeight: FontWeight.w600,
                                  color: operatorTone,
                                ),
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
                    // The whole card opens the conversation: a chevron says so, not a text link (M83).
                    Icon(Icons.chevron_right_rounded, key: const Key('sysop-card-chevron'), size: 18, color: c.accent),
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
        Semantics(
          container: true,
          header: true,
          child: Text(
            label,
            style: SbTheme.mono(
              fontSize: 10,
              height: 14 / 10,
              fontWeight: FontWeight.w700,
              color: c.textDim,
            ).copyWith(letterSpacing: 1.0),
          ),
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
    required this.onResolveWorktree,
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
  final ValueChanged<WorktreeRow> onResolveWorktree;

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
                tooltip: l10n.a11yNewAgentInRepo(group.name),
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
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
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
              child: WorktreeHomeRow(
                worktree: w,
                onOpen: ref.watch(worktreeScreenAvailableProvider)
                    ? () => unawaited(context.push(Routes.worktree(w.worktreeId)))
                    : null,
                onMerge: () => onMergeWorktree(w),
                onResolve: () => onResolveWorktree(w),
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
        // Its full words, whatever a narrow card cuts with an ellipsis (its context's state too).
        label: [a.semanticsLabel(context), if (row.context case final ctx?) ?_contextWords(context, ctx)].join(', '),
        // The card is one node to a screen reader: its next step and the stuck explanation are its actions.
        customSemanticsActions: {
          CustomSemanticsAction(label: l10n.pointAt): onPoint,
          if (next != null) CustomSemanticsAction(label: next): onTap,
          if (stuck) CustomSemanticsAction(label: l10n.cardStuckTitle): () => showStuckSheet(context, a),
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
                  // As tall as what it says (a starting card: a title and a folder), with no empty half; at least
                  // its sprite well and padding.
                  constraints: const BoxConstraints(minHeight: 68),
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
                                      // The agent axis: its icon and its word, alike for every state (stuck? too: its
                                      // explanation is the footer's action). At most a third of the screen: at large text its word ends in … before the title.
                                      ConstrainedBox(
                                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width / 3),
                                        child: CardStateChip(
                                          key: Key('home-state-${a.agentId}'),
                                          state: a.stateIcon,
                                          text: a.statusText(context),
                                          bold: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  // While it works, what it does this second (its live pulse) takes its line. A
                                  // fade-through: the old line is gone before the new one shows, so their glyphs never
                                  // overlap; the pulse's own ticks (124/142 → 129/142) just change the text.
                                  // Without a branch, the context's mark ends this line instead of a line of its own.
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        // A pulse that lapses while it still works is held a moment (HeldPulse), so
                                        // the line does not fade to the summary and back between two ticks.
                                        child: HeldPulse(
                                          pulse: pulse,
                                          working: a.axis == AgentAxis.working,
                                          builder: (context, pulse) => AnimatedSwitcher(
                                            key: Key('home-line-${a.agentId}'),
                                            duration: const Duration(milliseconds: 300),
                                            transitionBuilder: _fadeThrough,
                                            layoutBuilder: (current, previous) =>
                                                Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                                            child: pulse != null
                                                ? Text(
                                                    pulse.label,
                                                    key: const ValueKey('pulse'),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: SbTheme.mono(
                                                      fontSize: 12,
                                                      height: 18 / 12,
                                                      color: c.accentBright,
                                                    ),
                                                  )
                                                : Text(
                                                    row.detail,
                                                    key: const ValueKey('detail'),
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: SbTheme.sans(
                                                      fontSize: 12.5,
                                                      height: 18 / 12.5,
                                                      color: c.textMuted,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                      if (a.branch == null && row.context != null) ...[
                                        const SizedBox(width: 8),
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: _ContextBadge(contextMark: row.context!),
                                        ),
                                      ],
                                    ],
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
                                  if (a.branch != null) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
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
                  )
                // Stuck? asks nothing of you, but says why it thinks so: the same footer row as "Answer it".
                else if (stuck)
                  CardNextStep(
                    key: Key('home-next-${a.agentId}'),
                    text: l10n.cardStuckWhy,
                    tone: SbStateIcon.toneOf(c, SbState.stuck),
                    onTap: () => showStuckSheet(context, a),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A fade-through (Material's motion pattern): the leaving line fades out over the first half, the coming one fades in
/// (rising a little) over the second, so both are never drawn at once.
Widget _fadeThrough(Widget child, Animation<double> animation) => FadeTransition(
  opacity: CurvedAnimation(
    parent: animation,
    curve: const Interval(0.5, 1, curve: Curves.easeOut),
  ),
  child: SlideTransition(
    position: Tween(begin: const Offset(0, 0.2), end: Offset.zero).animate(animation),
    child: child,
  ),
);

/// A row's context in words, or null when its mark says it alone (ready).
String? _contextWords(BuildContext context, RowContext mark) {
  final text = context.l10n.rowContext(mark.name);
  return text.isEmpty ? null : text;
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
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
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
    final l10n = context.l10n;
    return Semantics(
      container: true,
      button: true,
      label: [shell.title, l10n.shellLabel, ?shell.message].join(', '),
      excludeSemantics: true,
      onTap: onTap,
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
              Text(l10n.shellLabel, style: SbTheme.mono(fontSize: 10.5, color: c.textDim)),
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
          Semantics(
            button: true,
            label: l10n.a11yWakeSession(parked.title),
            excludeSemantics: true,
            onTap: onWake,
            child: TextButton(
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
