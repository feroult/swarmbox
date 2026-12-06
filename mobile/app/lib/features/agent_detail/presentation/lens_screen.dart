import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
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
import '../../agents/domain/agent_card.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import '../../agents/presentation/held_pulse.dart';
import '../../agents/presentation/stuck_sheet.dart';
import '../../common/application/stale_provider.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/stale_banner.dart';
import '../../sysop/application/refresh.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/domain/sysop_home.dart';
import '../../sysop/presentation/sysop_dock.dart';
import '../../voice/application/speak_controller.dart';
import '../../voice/domain/speech.dart';
import '../application/closed_tab.dart';
import '../application/lens_presence.dart';
import '../application/lens_provider.dart';
import '../application/screen_poller.dart';
import '../application/summary_ask.dart';
import '../domain/lens.dart';
import 'closed_tab_view.dart';
import 'lens_sections.dart';
import 'terminal_screen.dart';

/// Agent screen (or dedicated Basic Shell screen when `lens.card.isShell`):
///
/// - For an **Agent**: compact header with sprite well, worktree branch and `>_` button (opens the Agent Terminal
///   full-screen terminal), top [SbStatusStrip], chronological Sysop reading + steps, blocked permission dialog when waiting,
///   clickable live Agent Terminal preview card, and a single dock whose segmented control sends through the sysop or
///   straight to the agent.
/// - For a **Shell**: its terminal, full screen ([TerminalScreen]); an agent's opens from `>_` and its preview.
class LensScreen extends ConsumerStatefulWidget {
  const LensScreen({super.key, required this.agentId});

  final String agentId;

  @override
  ConsumerState<LensScreen> createState() => _LensScreenState();
}

class _LensScreenState extends ConsumerState<LensScreen> {
  bool _directMode = false;
  late LensPresence _presence;

  /// The composer's field: "Say another way…" on a dialog puts the cursor there.
  final _composer = FocusNode();

  void _setMode(bool direct) {
    if (direct == _directMode) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _directMode = direct);
  }

  /// After a dialog was answered No: what to do instead goes straight to the agent, typed now.
  void _sayAnotherWay() {
    if (!mounted) return;
    setState(() => _directMode = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _composer.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    _presence = ref.read(lensPresenceProvider);
    _presence.show(widget.agentId);
    ref.read(seenTabsProvider); // remembers this tab's name, should it close while open
  }

  @override
  void didUpdateWidget(covariant LensScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agentId != widget.agentId) {
      _presence.show(widget.agentId);
      _directMode = false; // another agent: words go through the sysop until you choose otherwise
    }
  }

  @override
  void dispose() {
    _presence.hide(widget.agentId);
    _composer.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.read(hapticsProvider).medium();
    final ask = ref.read(canSummarizeProvider) && ref.read(unableProvider) == null
        ? ref.read(summaryAskProvider(widget.agentId).notifier).ask()
        : null;
    await Future.wait([ref.read(homeRefreshProvider)(), ?ask]);
  }

  @override
  Widget build(BuildContext context) {
    _presence = ref.watch(lensPresenceProvider);
    final c = SbColors.of(context);
    final l10n = context.l10n;

    // Unknown is not absent (M70): until the box's state arrives the Lens shows its shape, and only a tab the box is
    // known not to have is "closed".
    final known = ref.watch(knownLensProvider(widget.agentId));
    if (known.isUnknown) return const _LensSkeleton();
    final lens = known.valueOrNull;
    if (lens == null) return ClosedTabView(agentId: widget.agentId);

    // A shell is its terminal: it opens straight into it, full screen.
    if (lens.card.isShell) {
      return TerminalScreen(key: ValueKey(widget.agentId), agentId: widget.agentId);
    }

    final card = lens.card;
    // Words spoken straight to the agent that the box was not sure of come back to the field to check: in Direct mode,
    // so that sending them still goes to the agent.
    ref.listen<Speech>(speakProvider, (_, next) {
      if (next is SpeechReview && next.direct) _setMode(true);
    });
    final blocked = card.status == AgentStatus.blocked;
    final offline = ref.watch(unableProvider) == Unable.offline;

    return Scaffold(
      body: AdaptiveSafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AgentHeader(
              lens: lens,
              agentId: widget.agentId,
              onOpenTerminal: () => unawaited(context.push(Routes.terminal(widget.agentId))),
              onActions: (anchor) => unawaited(
                showAgentActions(
                  context,
                  ref,
                  card,
                  pointedId: ref.read(sysopHomeProvider)?.pointed?.agentId,
                  inLens: true,
                  anchor: anchor,
                ),
              ),
            ),
            _AgentStatusStrip(lens: lens),
            const StaleBanner(),
            Expanded(
              // Pull down: a fresh summary of the tab (where the box sums up), and the link tried again now.
              child: RefreshIndicator.adaptive(
                key: const Key('lens-refresh'),
                onRefresh: _refresh,
                color: c.accent,
                child: ListView(
                  key: const Key('lens-body'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  children: [
                    LensTimeline(lens: lens),
                    if (blocked) ...[
                      const SizedBox(height: 14),
                      LensDialog(card: card, onSayAnotherWay: _sayAnotherWay),
                    ],
                    const SizedBox(height: 14),
                    _AgentTerminalPreview(
                      agentId: widget.agentId,
                      progress: card.shownProgress,
                      onOpen: () => unawaited(context.push(Routes.terminal(widget.agentId))),
                    ),
                  ],
                ),
              ),
            ),
            // The composer: where the words go, as the platform's segmented control over the whole row, then the field
            // (its placeholder short, so it is never cut). Offline nothing can be sent, so there is no mode to choose.
            SysopDock(
              placeholder: _directMode ? l10n.lensComposerDirect : l10n.lensComposerSysop,
              agentHint: widget.agentId,
              directStyle: _directMode,
              focusNode: _composer,
              // A long press on the mic speaks straight to this agent (M78), as Direct mode types to it.
              speakTo: card,
              topBanner: offline
                  ? null
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: _ModeControl(direct: _directMode, onChanged: _setMode),
                    ),
              onSendOverride: _directMode
                  ? (text) => ref.read(sysopCommandsProvider).send(widget.agentId, input: false, text: text)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// The Lens before the box's state arrives (M70): the header's shape (its sprite and title still to come), then the
/// timeline, the terminal card and the composer in quiet blocks; slow, it says so and offers Retry (M67's slot).
class _LensSkeleton extends StatelessWidget {
  const _LensSkeleton();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget line(double? width, {double height = 10}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SbSkeleton(width: width, height: height),
      ),
    );
    return Scaffold(
      key: const Key('lens-skeleton'),
      body: AdaptiveSafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Container(
                padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.separator)),
                ),
                child: const Row(
                  children: [
                    BackToSysop(),
                    SbSkeleton(width: 32, height: 32, radius: 10),
                    SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SbSkeleton(width: 140, height: 13),
                        SizedBox(height: 6),
                        SbSkeleton(width: 90, height: 9),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: LoadingSlot(
                child: ListView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                  children: [
                    line(220, height: 12),
                    line(null),
                    line(260),
                    const SizedBox(height: 8),
                    for (final w in const [180.0, 150.0, 200.0]) line(w, height: 9),
                    const SizedBox(height: 14),
                    Container(
                      height: 168,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.surfaceRaised,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: c.separator),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          line(120, height: 9),
                          line(null, height: 8),
                          line(240, height: 8),
                          line(200, height: 8),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 16), child: SbSkeleton(height: 44, radius: 22)),
          ],
        ),
      ),
    );
  }
}

class _AgentHeader extends StatelessWidget {
  const _AgentHeader({required this.lens, required this.agentId, this.onOpenTerminal, this.onActions});

  final Lens? lens;
  final String agentId;
  final VoidCallback? onOpenTerminal;

  /// Opens the agent's actions, anchored at the button (where a tablet's menu points).
  final ValueChanged<Rect>? onActions;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final card = lens?.card;
    final hasBranch = card?.branch != null;
    final sub = lens == null
        ? null
        : (hasBranch
              ? (lens!.base != null ? l10n.branchToBase(card!.branch!, lens!.base!) : card!.branch!)
              : lens!.cwd);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.separator)),
        ),
        child: Row(
          children: [
            const BackToSysop(),
            if (card != null) ...[
              SbSpriteWell(sprite: card.sprite, size: 32, spriteSize: 16),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      card?.title ?? agentId,
                      key: const Key('lens-title'),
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
                  if (sub != null)
                    Row(
                      children: [
                        if (hasBranch) ...[SbIcon('branch-sm', size: 11, color: c.textDim), const SizedBox(width: 4)],
                        Expanded(
                          child: Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.mono(fontSize: 10.5, height: 15 / 10.5, color: c.textDim),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (onOpenTerminal != null)
              IconButton(
                key: const Key('open-agent-terminal'),
                tooltip: l10n.lensOpenTerminal,
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded),
                onPressed: onOpenTerminal,
                icon: ExcludeSemantics(
                  child: Text(
                    '>_',
                    style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: c.textMuted),
                  ),
                ),
              ),
            if (onActions != null)
              Builder(
                builder: (button) => Semantics(
                  container: true,
                  identifier: 'lens.actions',
                  child: IconButton(
                    key: const Key('lens-actions'),
                    tooltip: l10n.agentActionMenu,
                    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded),
                    onPressed: () {
                      final box = button.findRenderObject()! as RenderBox;
                      onActions!(box.localToGlobal(Offset.zero) & box.size);
                    },
                    icon: Icon(
                      isCupertino(context) ? Icons.more_horiz_rounded : Icons.more_vert_rounded,
                      size: 22,
                      color: c.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The Lens's one line of state under its header (M72): the only place its progress is shown. Offline, a working
/// agent's strip says when it was last seen so, dimmed and still (no live line under it); stuck, a tap opens the stuck
/// sheet with the ways out.
class _AgentStatusStrip extends ConsumerWidget {
  const _AgentStatusStrip({required this.lens});

  final Lens lens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final card = lens.card;
    final elapsed = ref.watch(elapsedProvider(lens.stateSince));
    final dur = elapsed == null ? null : _duration(context, elapsed);
    final axis = card.axis;
    final icon = SbStateIcon(card.stateIcon, size: 15);
    final tone = SbStateIcon.toneOf(c, card.stateIcon);
    final label = l10n.lensState(axis.name);
    final pulse = card.pulse;
    final stale = ref.watch(staleProvider);

    if (stale != null && (axis == AgentAxis.working || axis == AgentAxis.starting)) {
      final progress = card.shownProgress;
      final what = progress == null ? l10n.lensLastSeenWorking : l10n.lensLastSeenWorkingAt(progress);
      return SbStatusStrip(
        key: const Key('lens-state-stale'),
        label: stale.lastLive == null ? what : l10n.lensLastSeenTime(what, stale.lastLive!),
        leading: Opacity(opacity: 0.55, child: icon),
        tone: c.textDim,
      );
    }

    return switch (axis) {
      // A pulse that lapses while it still works is held a moment (HeldPulse): no fade out and in between ticks.
      AgentAxis.working || AgentAxis.starting => HeldPulse(
        pulse: pulse,
        working: axis == AgentAxis.working,
        builder: (context, pulse) => SbStatusStrip(
          key: const Key('lens-state'),
          label: label,
          leading: icon,
          tone: tone,
          progress: card.shownProgress,
          progressColor: SbSpriteWell.accentOf(card.sprite),
          trailing: card.shownProgress != null ? '${card.shownProgress}%' : dur,
          // What it does this second slides in under the strip, and goes when it stops; its ticks change it in place.
          detail: pulse == null
              ? null
              : Text(
                  pulse.label,
                  key: const ValueKey(
                    'lens-pulse',
                  ), // one key: a tick changes the words in place, no cross-fade of digits
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.accentBright),
                ),
        ),
      ),
      AgentAxis.stuck => SbStatusStrip(
        key: const Key('lens-state'),
        label: label,
        leading: icon,
        tone: tone,
        highlighted: true,
        trailing: dur,
        // A tap explains why it may be stuck, with the ways out (the same sheet as the home card's): a button with a
        // chevron and "What to do", so it reads as one, and a hint for VoiceOver and TalkBack.
        onTap: () => showStuckSheet(context, card),
        action: l10n.lensStuckAction,
        hint: l10n.lensStuckHint,
        identifier: 'lens.stuck-strip',
      ),
      AgentAxis.blocked => SbStatusStrip(
        key: const Key('lens-state'),
        label: label,
        leading: icon,
        tone: tone,
        highlighted: true,
        // Only the state and how long: the dialog's command is the card's, below, and is not said twice.
        trailing: dur,
      ),
      AgentAxis.done || AgentAxis.error => SbStatusStrip(
        key: const Key('lens-state'),
        label: label,
        leading: icon,
        tone: tone,
        trailing: dur,
      ),
      AgentAxis.idle => SbStatusStrip(
        key: const Key('lens-state'),
        label: label,
        leading: icon,
        tone: tone,
        trailing: card.background != null && card.background! > 0 ? card.backgroundText(context) : lens.cwd,
      ),
    };
  }
}

/// Clickable compact live preview of the agent's terminal inside the Agent screen; offline, its header says when it was
/// last seen instead of "live" (M59). It is the screen, never a count of its own: the strip above has the progress, and
/// when that moves the screen is read again at once, so the two never tell different numbers (M72).
class _AgentTerminalPreview extends ConsumerStatefulWidget {
  const _AgentTerminalPreview({required this.agentId, required this.progress, required this.onOpen});

  final String agentId;

  /// The strip's progress (its pulse's, else its status's).
  final int? progress;
  final VoidCallback onOpen;

  @override
  ConsumerState<_AgentTerminalPreview> createState() => _AgentTerminalPreviewState();
}

class _AgentTerminalPreviewState extends ConsumerState<_AgentTerminalPreview> {
  @override
  void didUpdateWidget(covariant _AgentTerminalPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress != widget.progress &&
        oldWidget.agentId == widget.agentId &&
        ref.read(staleProvider) == null) {
      ref.read(screenProvider(widget.agentId).notifier).poke();
    }
  }

  @override
  Widget build(BuildContext context) {
    final agentId = widget.agentId;
    final onOpen = widget.onOpen;
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final stale = ref.watch(staleProvider);
    final label = switch (stale) {
      null => l10n.agentTerminalLabel,
      Stale(lastLive: final at?) => l10n.staleLastSeen(at),
      Stale() => l10n.staleLastSeenUnknown,
    };
    return Semantics(
      container: true,
      button: true,
      label: label,
      hint: l10n.lensOpenTerminal,
      excludeSemantics: true,
      onTap: onOpen,
      child: InkWell(
        key: const Key('agent-terminal-preview'),
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.separatorStrong),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                color: c.surfaceRaised,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        key: const Key('agent-terminal-label'),
                        style: SbTheme.mono(fontSize: 10.5, color: stale == null ? c.textDim : c.warning),
                      ),
                    ),
                    // The whole card opens the terminal (offline too: its last screen); a chevron says so, not a link.
                    Icon(
                      Icons.chevron_right_rounded,
                      key: const Key('agent-terminal-chevron'),
                      size: 18,
                      color: c.textDim,
                    ),
                  ],
                ),
              ),
              LensScreenText(
                agentId: agentId,
                height: 188,
                showHeader: false,
                borderRadius: BorderRadius.zero,
                onTap: onOpen,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the composer's words go: through the sysop, or straight into the agent's terminal as typed. iOS's sliding
/// segmented control, Material 3's segmented button on Android; a light selection haptic on a change.
class _ModeControl extends StatelessWidget {
  const _ModeControl({required this.direct, required this.onChanged});

  final bool direct;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    // A narrow phone shrinks the words a little rather than cut them.
    Widget word(String text, Key key) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        key: key,
        maxLines: 1,
        textAlign: TextAlign.center,
        style: SbTheme.sans(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
    final sysop = word(l10n.lensModeSysop, const Key('mode-sysop'));
    final straight = word(l10n.lensModeDirect, const Key('mode-direct'));
    final Widget control = isCupertino(context)
        ? CupertinoSlidingSegmentedControl<bool>(
            key: const Key('lens-mode'),
            groupValue: direct,
            thumbColor: direct ? c.warning.withValues(alpha: 0.9) : c.surface,
            backgroundColor: c.quiet,
            padding: const EdgeInsets.all(3),
            onValueChanged: (v) {
              if (v != null) onChanged(v);
            },
            children: {
              false: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: c.text),
                  child: sysop,
                ),
              ),
              true: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: direct ? c.background : c.text),
                  child: straight,
                ),
              ),
            },
          )
        : SegmentedButton<bool>(
            key: const Key('lens-mode'),
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.padded,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              selectedBackgroundColor: direct ? c.warning.withValues(alpha: 0.18) : c.accentBg,
              selectedForegroundColor: direct ? c.warning : c.accent,
              foregroundColor: c.textMuted,
              side: BorderSide(color: c.separatorStrong),
            ),
            segments: [
              ButtonSegment(value: false, label: sysop),
              ButtonSegment(value: true, label: straight),
            ],
            selected: {direct},
            onSelectionChanged: (s) => onChanged(s.first),
          );
    return Semantics(
      label: l10n.lensModeLabel,
      container: true,
      child: SizedBox(width: double.infinity, child: control),
    );
  }
}

String _duration(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inHours > 0) return l10n.durationHours(d.inHours, d.inMinutes % 60);
  if (d.inMinutes > 0) return l10n.durationMinutes(d.inMinutes, d.inSeconds % 60);
  return l10n.durationSeconds(d.inSeconds);
}
