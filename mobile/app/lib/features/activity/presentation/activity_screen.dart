import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../sysop/domain/sysop_home.dart';
import '../../sysop/domain/turn.dart';
import '../../sysop/presentation/held_action.dart';
import '../../sysop/presentation/question_block.dart';
import '../application/activity_provider.dart';
import '../domain/activity.dart';

/// 09 · Activity (design.css `.ev`, ux §3): what needs you (a held action with Allow and Cancel as on home, the sysop's
/// open question, the agents that wait, are blocked or failed: each opens its Lens), the day's goals (read only), and
/// the sysop itself (what it does, how much it does alone). Automations and notes come with their waves.
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final activity = ref.watch(activityProvider);
    return ScreenFrame(
      title: l10n.activityTitle,
      after: [TextSpan(text: l10n.activityKind)],
      child: activity == null
          ? const SizedBox.shrink()
          : ListView(
              key: const Key('activity'),
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (activity.isQuiet)
                  const _Quiet()
                else ...[
                  SetHead(l10n.activityNeedsYou, first: true),
                  ..._needsYou(context, activity),
                  if (activity.today.isNotEmpty) ...[
                    SetHead(l10n.activityToday),
                    for (final (i, t) in activity.today.indexed)
                      _GoalRow(key: Key('today-${t.goalId}'), turn: t, hairline: i > 0),
                  ],
                ],
                if (activity.hasSysop) ...[SetHead(l10n.activitySysop), _SysopRow(activity: activity)],
              ],
            ),
    );
  }

  List<Widget> _needsYou(BuildContext context, Activity a) {
    final l10n = context.l10n;
    if (a.needsYouCount == 0) {
      return [
        _Ev(
          key: const Key('needs-nothing'),
          mark: _Mark.text('✓', SbColors.of(context).success),
          title: l10n.activityNothingNeedsYou,
          muted: true,
        ),
      ];
    }
    return [
      for (final h in a.held)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: HeldActionBlock(held: h),
        ),
      for (final q in a.questions)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: QuestionBlock(question: q),
        ),
      for (final (i, (agent, need)) in a.agents.indexed) _AgentNeedRow(agent: agent, need: need, hairline: i > 0),
    ];
  }
}

/// Nothing needs you and nothing was asked today: said plainly, with the cube.
class _Quiet extends StatelessWidget {
  const _Quiet();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Padding(
      key: const Key('activity-empty'),
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
      child: Column(
        children: [
          const SbCubeMark(size: 48),
          const SizedBox(height: 16),
          Text(
            l10n.activityEmpty, // sans 15/22, the text colour
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.text),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.activityEmptyHint, // sans 14/21, muted
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// What sits in an event's mark column: a glyph in a colour, a state dot, or a sprite.
final class _Mark {
  const _Mark.text(this.text, this.color) : dot = null, sprite = null;
  const _Mark.dot(SbDot this.dot) : text = null, color = null, sprite = null;
  const _Mark.sprite(String this.sprite) : text = null, color = null, dot = null;

  final String? text;
  final Color? color;
  final SbDot? dot;
  final String? sprite;
}

/// `.ev`: the mark (20 wide), the event in sans 14/20 · 600 with a mono 11/16 line under it, the time on the right; a
/// hairline from the text's start between rows. A tap opens what it is about, when it is about something.
class _Ev extends StatelessWidget {
  const _Ev({
    super.key,
    required this.mark,
    required this.title,
    this.detail,
    this.time,
    this.hairline = false,
    this.onTap,
    this.onLongPress,
    this.muted = false,
  });

  final _Mark mark;
  final String title;
  final String? detail;
  final String? time;
  final bool hairline;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final markWidget = switch (mark) {
      _Mark(:final String text, :final color) => Text(
        text,
        textAlign: TextAlign.center,
        style: SbTheme.mono(fontSize: 13, height: 20 / 13, fontWeight: FontWeight.w700, color: color),
      ),
      _Mark(:final SbDot dot) => SizedBox(height: 20, child: Center(child: SbStateDot(dot))),
      _Mark(:final String sprite) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Center(child: SbSprite(sprite, size: 16)),
      ),
      _ => const SizedBox.shrink(),
    };
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 20, child: markWidget),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.sans(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: muted ? FontWeight.w400 : FontWeight.w600,
                    color: muted ? c.textMuted : c.text,
                  ),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                  ),
              ],
            ),
          ),
          if (time != null) ...[
            const SizedBox(width: 12),
            Text(
              time!,
              style: SbTheme.mono(fontSize: 11, height: 20 / 11, color: c.textDim),
            ),
          ],
          if (onTap != null) ...[
            const SizedBox(width: 8),
            SizedBox(
              height: 20,
              child: Center(child: SbIcon('chev-right', color: c.textDim)),
            ),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hairline)
          Padding(
            padding: const EdgeInsets.only(left: 48, right: 16),
            child: Container(height: 1, color: c.separator),
          ),
        if (onTap == null)
          MergeSemantics(child: row)
        else
          Semantics(
            button: true,
            child: InkWell(onTap: onTap, onLongPress: onLongPress, child: row),
          ),
      ],
    );
  }
}

/// An agent that needs you: blocked, waiting for an answer, or failed; its summary's first sentence under it. A tap
/// opens its Lens.
class _AgentNeedRow extends ConsumerWidget {
  const _AgentNeedRow({required this.agent, required this.need, required this.hairline});

  final AgentCard agent;
  final AgentNeed need;
  final bool hairline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return _Ev(
      key: Key('need-${agent.agentId}'),
      mark: switch (need) {
        AgentNeed.blocked => _Mark.text('!', c.warning),
        AgentNeed.waiting => _Mark.text('●', c.attention),
        AgentNeed.failed => _Mark.text('✕', c.danger),
      },
      title: l10n.activityAgentNeeds(need.name, agent.title),
      detail:
          agent.summary?.firstSentence ?? agent.message ?? (need == AgentNeed.blocked ? l10n.activityDialogOpen : null),
      hairline: hairline,
      onTap: () => openLens(context, agent),
      onLongPress: () => showAgentActions(context, ref, agent),
    );
  }
}

/// A goal of the day: your words, where they came from and where the goal is, its time. It only reads.
class _GoalRow extends StatelessWidget {
  const _GoalRow({super.key, required this.turn, required this.hairline});

  final Turn turn;
  final bool hairline;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final mark = switch (turn.phase) {
      GoalPhase.running => const _Mark.dot(SbDot.working),
      GoalPhase.queued => _Mark.text('…', c.textDim),
      GoalPhase.waiting => _Mark.text('●', c.attention),
      GoalPhase.done => _Mark.text('✓', c.success),
      GoalPhase.failed => _Mark.text('✕', c.danger),
      GoalPhase.stopped => _Mark.text('■', c.textDim),
      GoalPhase.unknown => _Mark.text('·', c.textDim),
    };
    final time = DateFormat.Hm(Localizations.localeOf(context).toLanguageTag()).format(turn.createdAt.toLocal());
    final origin = l10n.goalOrigin(turn.origin.name);
    final where = turn.target == null ? origin : '$origin · ${turn.target!.title}';
    return _Ev(
      mark: mark,
      title: turn.text,
      detail: l10n.goalLine(where, l10n.goalState(turn.phase.name)),
      time: time,
      hairline: hairline,
    );
  }
}

/// The sysop itself: what it is doing in its words, and how much it does alone. A tap opens Settings, where the
/// autonomy is explained.
class _SysopRow extends StatelessWidget {
  const _SysopRow({required this.activity});

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sentence = activity.sentence;
    return _Ev(
      key: const Key('activity-sysop'),
      mark: const _Mark.sprite('sysop'),
      title: sentence == null || sentence.isEmpty ? l10n.headSysop(activity.sysopActivity.name) : sentence,
      detail: l10n.autonomyLine(l10n.autonomyName(activity.autonomy.name)),
      onTap: () => context.push(Routes.settings),
    );
  }
}
