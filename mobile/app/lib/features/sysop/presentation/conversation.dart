import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/sysop_home.dart';
import '../domain/turn.dart';
import 'held_action.dart';

/// The conversation of screen 04 (design.css `.feed`): each goal as your words and the sysop's turn, the newest at
/// the bottom, above the dock.
class Conversation extends StatelessWidget {
  const Conversation({super.key, required this.home});

  final SysopHome home;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    if (!home.hasSysop || home.turns.isEmpty) {
      return Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            home.hasSysop ? l10n.feedEmpty : l10n.feedNoSysop,
            style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
          ),
        ),
      );
    }
    final turns = home.turns.reversed.toList();
    return ListView.separated(
      key: const Key('conversation'),
      reverse: true, // the newest at the bottom, as the design's feed is anchored there
      padding: const EdgeInsets.all(16),
      itemCount: turns.length,
      separatorBuilder: (_, _) => const SizedBox(height: 24),
      itemBuilder: (context, i) => _TurnView(turn: turns[i]),
    );
  }
}

class _TurnView extends StatelessWidget {
  const _TurnView({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final origin = l10n.goalOrigin(turn.origin.name);
    final time = DateFormat.Hm(Localizations.localeOf(context).toLanguageTag()).format(turn.createdAt.toLocal());
    final meta = turn.target == null
        ? l10n.goalMetaNoTarget(origin, time)
        : l10n.goalMeta(origin, turn.target!.title, time);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // .you: your words, right, at most 288 wide
        Align(
          alignment: Alignment.centerRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 288),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.surfaceHover,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(18),
                      bottomRight: Radius.circular(4),
                      bottomLeft: Radius.circular(18),
                    ),
                  ),
                  child: Text(
                    turn.text,
                    style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.text),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    meta,
                    style: SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: c.textDim),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        // .turn: the sysop's head, its actions, what it holds, its words
        Row(
          children: [
            const SbSprite('sysop', size: 16),
            const SizedBox(width: 8),
            Text(
              l10n.turnSysop,
              style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
            ),
          ],
        ),
        for (final step in turn.steps) ...[const SizedBox(height: 6), _StepRow(step: step)],
        if (turn.held != null) ...[const SizedBox(height: 12), HeldActionBlock(held: turn.held!)],
        if (turn.reply != null) ...[
          const SizedBox(height: 12),
          Text(
            turn.reply!,
            style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
          ),
        ],
      ],
    );
  }
}

/// One of the sysop's actions (design.css `.acts li`): ✓ done in green, ● live in peach, ✕ failed in red.
class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});

  final StepLine step;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final (mark, markColor, textColor) = switch (step.mark) {
      StepMark.done => ('✓', c.success, c.textDim),
      StepMark.live => ('●', c.attention, c.textMuted),
      StepMark.failed => ('✕', c.danger, c.textDim),
    };
    final style = SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: textColor);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 16,
          child: Text(
            mark,
            textAlign: TextAlign.center,
            style: style.copyWith(color: markColor),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(step.label, style: style)),
      ],
    );
  }
}
