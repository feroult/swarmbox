import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import '../../agents/presentation/card_status.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../sysop/application/refresh.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/sysop_dock.dart';
import '../application/closed_tab.dart';
import '../application/lens_presence.dart';
import '../application/lens_provider.dart';
import '../application/summary_ask.dart';
import '../domain/lens.dart';
import 'closed_tab_view.dart';
import 'lens_sections.dart';
import 'terminal_screen.dart';

/// Agent screen (or dedicated Basic Shell screen when `lens.card.isShell`):
///
/// - For an **Agent**: compact header with sprite well, worktree branch and `>_` button (opens the Agent Terminal
///   full-screen terminal), top [SbStatusStrip], chronological Sysop reading + steps, blocked permission dialog when waiting,
///   clickable live Agent Terminal preview card, and a single dock with `SYSOP | DIRECT` switch.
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
    }
  }

  @override
  void dispose() {
    _presence.hide(widget.agentId);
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
    final lens = ref.watch(lensProvider(widget.agentId));
    final c = SbColors.of(context);
    final l10n = context.l10n;

    if (lens == null) return ClosedTabView(agentId: widget.agentId);

    // A shell is its terminal: it opens straight into it, full screen.
    if (lens.card.isShell) {
      return TerminalScreen(agentId: widget.agentId);
    }

    final card = lens.card;
    final blocked = card.status == AgentStatus.blocked;

    return Scaffold(
      body: SafeArea(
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
                    if (blocked) ...[const SizedBox(height: 14), LensDialog(card: card)],
                    const SizedBox(height: 14),
                    _AgentTerminalPreview(
                      agentId: widget.agentId,
                      onOpen: () => unawaited(context.push(Routes.terminal(widget.agentId))),
                    ),
                  ],
                ),
              ),
            ),
            SysopDock(
              placeholder: _directMode ? l10n.typeIntoTerminal(card.title) : l10n.tellSysopAbout(card.title),
              agentHint: widget.agentId,
              directStyle: _directMode,
              topBanner: _directMode
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                      child: Text(
                        l10n.directModeWarn(card.title.toUpperCase()),
                        style: SbTheme.mono(fontSize: 10, fontWeight: FontWeight.w600, color: c.warning),
                      ),
                    )
                  : null,
              leading: _ModeToggle(direct: _directMode, onChanged: (v) => setState(() => _directMode = v)),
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
                tooltip: l10n.openTerminal,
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
                builder: (button) => IconButton(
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
          ],
        ),
      ),
    );
  }
}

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

    return switch (axis) {
      AgentAxis.working || AgentAxis.starting => SbStatusStrip(
        key: const Key('lens-state'),
        label: label,
        leading: icon,
        tone: tone,
        progress: card.shownProgress,
        progressColor: SbSpriteWell.accentOf(card.sprite),
        trailing: card.shownProgress != null ? '${card.shownProgress}%' : dur,
        // What it does this second slides in under the strip, and goes when it stops.
        detail: pulse == null
            ? null
            : Text(
                pulse.label,
                key: ValueKey('lens-pulse-${pulse.label}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.accentBright),
              ),
      ),
      AgentAxis.stuck => SbStatusStrip(
        key: const Key('lens-state'),
        label: label,
        leading: icon,
        tone: tone,
        highlighted: true,
        trailing: dur,
        // A tap explains why it may be stuck; its button opens the terminal, to see what it does.
        onTap: () =>
            showStuckSheet(context, card, onOpen: () => unawaited(context.push(Routes.terminal(card.agentId)))),
      ),
      AgentAxis.blocked => SbStatusStrip(
        key: const Key('lens-state'),
        label: label,
        leading: icon,
        tone: tone,
        highlighted: true,
        trailing: card.message ?? card.blockedKind ?? dur,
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

/// Clickable compact live preview of the agent's terminal inside the Agent screen.
class _AgentTerminalPreview extends StatelessWidget {
  const _AgentTerminalPreview({required this.agentId, required this.onOpen});

  final String agentId;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Semantics(
      container: true,
      button: true,
      label: '${l10n.agentTerminalLabel}, ${l10n.openTerminal}',
      excludeSemantics: true,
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
                      child: Text(l10n.agentTerminalLabel, style: SbTheme.mono(fontSize: 10.5, color: c.textDim)),
                    ),
                    Text(
                      l10n.openTerminal,
                      style: SbTheme.sans(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.accent),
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

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.direct, required this.onChanged});

  final bool direct;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeChip(
            key: const Key('mode-sysop'),
            label: l10n.modeSysop,
            active: !direct,
            bg: c.accentStrong,
            fg: c.onAccentStrong,
            onTap: () => onChanged(false),
          ),
          _ModeChip(
            key: const Key('mode-direct'),
            label: l10n.modeDirect,
            active: direct,
            bg: c.warning,
            fg: c.background,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    super.key,
    required this.label,
    required this.active,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      button: true,
      selected: active,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            height: double.infinity,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: active ? bg : const Color(0x00000000),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              style: SbTheme.mono(fontSize: 10, fontWeight: FontWeight.w700, color: active ? fg : c.textDim),
            ),
          ),
        ),
      ),
    );
  }
}

String _duration(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inHours > 0) return l10n.durationHours(d.inHours, d.inMinutes % 60);
  if (d.inMinutes > 0) return l10n.durationMinutes(d.inMinutes, d.inSeconds % 60);
  return l10n.durationSeconds(d.inSeconds);
}
