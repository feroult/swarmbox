import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/screen_frame.dart';
import '../../sysop/presentation/sysop_dock.dart';
import '../application/lens_provider.dart';
import '../domain/lens.dart';
import 'lens_sections.dart';

/// 06 · an agent's Lens (design.css `.lens-head`, `.lens-body`): its state large and its facts, the sysop's summary
/// (Refresh asks for one), then the tab's redacted screen, the main surface for seeing what goes on (read every 2 s
/// while seen), with what you type into the tab right under it, as in a terminal: its own dialog to answer when it is
/// blocked (07), else a line to run with the keys at hand; last, what the sysop did in this tab. The dock asks the
/// sysop about it.
class LensScreen extends ConsumerWidget {
  const LensScreen({super.key, required this.agentId});

  final String agentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lens = ref.watch(lensProvider(agentId));
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _LensHead(lens: lens, agentId: agentId),
            Expanded(
              child: lens == null
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        l10n.tabClosed,
                        style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                      ),
                    )
                  : Builder(
                      builder: (context) {
                        final blocked = lens.card.status == AgentStatus.blocked;
                        // The screen is the main surface: 45 % of the phone's height, at least 280, at most 55 %.
                        final viewport = MediaQuery.sizeOf(context).height;
                        // Blocked, it keeps to 280 so its dialog, right under it, is reached sooner.
                        final screenHeight = blocked
                            ? 280.0
                            : math.min(math.max(280.0, viewport * 0.45), viewport * 0.55).roundToDouble();
                        return ListView(
                          key: const Key('lens-body'),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          children: [
                            _Hero(lens: lens),
                            const SizedBox(height: 16),
                            _Facts(lens: lens),
                            const SizedBox(height: 24),
                            LensSummary(lens: lens), // ends with Refresh's row, or its room
                            const SizedBox(height: 12),
                            LensScreenText(agentId: agentId, height: screenHeight),
                            const SizedBox(height: 8),
                            if (blocked)
                              LensDialog(card: lens.card)
                            else
                              LensRun(
                                agentId: agentId,
                                // The keys at hand when the agent waits for an answer, folded away otherwise.
                                keysOpen: lens.card.summary?.attention == Attention.waiting,
                              ),
                            if (lens.steps.isNotEmpty) ...[const SizedBox(height: 24), _SysopHere(lens: lens)],
                          ],
                        );
                      },
                    ),
            ),
            if (lens != null)
              SysopDock(placeholder: l10n.askAbout(lens.card.title), agentHint: agentId, speakWithLabel: true),
          ],
        ),
      ),
    );
  }
}

class _LensHead extends StatelessWidget {
  const _LensHead({required this.lens, required this.agentId});

  final Lens? lens;
  final String agentId;

  @override
  Widget build(BuildContext context) {
    final card = lens?.card;
    return ScreenHead(
      title: card?.title ?? agentId,
      titleKey: const Key('lens-title'),
      after: [if (card != null) TextSpan(text: context.l10n.lensKind(card.kindName, card.index))],
    );
  }
}

/// `.hero`: the sprite at 48, the state large (blocked in amber), progress and time in it, the message, the bar.
class _Hero extends ConsumerWidget {
  const _Hero({required this.lens});

  final Lens lens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final card = lens.card;
    final elapsed = ref.watch(elapsedProvider(lens.stateSince));
    final duration = elapsed == null ? null : _duration(context, elapsed);
    final small = card.progress != null && duration != null
        ? l10n.lensProgressElapsed(card.progress!, duration)
        : (card.progress != null ? '${card.progress}%' : duration);
    return Row(
      children: [
        SbSprite(card.sprite, size: 48),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: l10n.lensState(card.status.name), // .state: sans 22/28 · 600
                      style: SbTheme.sans(
                        fontSize: 22,
                        height: 28 / 22,
                        fontWeight: FontWeight.w600,
                        color: card.status == AgentStatus.blocked ? c.warning : c.text,
                      ).copyWith(letterSpacing: -0.22),
                    ),
                    if (small != null)
                      TextSpan(
                        text: '  $small', // small: mono 12, dim
                        style: SbTheme.mono(fontSize: 12, color: c.textDim),
                      ),
                  ],
                ),
                key: const Key('lens-state'),
              ),
              if (card.message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    card.message!, // .msg: mono 12/16
                    style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.textMuted),
                  ),
                ),
              if (card.progress != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(1),
                    child: SizedBox(
                      height: 2, // .prog
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(color: c.quiet),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: card.progress! / 100,
                            child: ColoredBox(color: c.accent),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _duration(BuildContext context, Duration d) {
    final l10n = context.l10n;
    if (d.inHours > 0) return l10n.durationHours(d.inHours, d.inMinutes % 60);
    if (d.inMinutes > 0) return l10n.durationMinutes(d.inMinutes, d.inSeconds % 60);
    return l10n.durationSeconds(d.inSeconds);
  }
}

/// `.facts-2`: the branch and where it merges, the folder, the sysop's context.
class _Facts extends StatelessWidget {
  const _Facts({required this.lens});

  final Lens lens;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final style = SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim);
    Widget fact(String icon, String text, {Color? color, Key? key}) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        key: key,
        children: [
          SbIcon(icon, size: 12, color: color ?? c.textDim),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
    final branch = lens.card.branch;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (branch != null)
          fact(
            'branch-sm',
            lens.base == null ? branch : l10n.branchToBase(branch, lens.base!),
            key: const Key('lens-branch'),
          ),
        fact('folder-sm', lens.cwd, key: const Key('lens-cwd')),
        if (lens.context != null)
          fact(
            'book-sm',
            l10n.contextState(lens.context!.name),
            color: switch (lens.context!) {
              LensContext.ready => c.success,
              LensContext.preparing => c.accentBright,
              LensContext.none => c.warning,
              LensContext.off => c.textDim,
            },
            key: const Key('lens-context'),
          ),
      ],
    );
  }
}

/// What the sysop did in this tab: the design's `.section-h` with today's count, and the conversation's marks.
class _SysopHere extends StatelessWidget {
  const _SysopHere({required this.lens});

  final Lens lens;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // .section-h, with how many of its actions were today (the design's footer row, folded in).
        LensSectionHead(label: context.l10n.lensSysopHereToday(lens.stepsToday), key: const Key('lens-actions')),
        const SizedBox(height: 8),
        for (final step in lens.steps)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 16,
                  child: Text(
                    step.done ? '✓' : '●',
                    textAlign: TextAlign.center,
                    style: style.copyWith(color: step.done ? c.success : c.attention),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(step.label, style: step.done ? style : style.copyWith(color: c.textMuted)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
