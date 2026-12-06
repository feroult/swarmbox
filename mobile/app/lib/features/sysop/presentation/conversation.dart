import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../common/presentation/linked_text.dart';
import '../application/sysop_home_provider.dart';
import '../domain/briefing_catch_up.dart';
import '../domain/sysop_home.dart';
import '../domain/turn.dart';
import 'held_action.dart';
import 'question_block.dart';
import 'sysop_prose.dart';

/// The conversation of screen 04 (design.css `.feed`): each goal as your words and the sysop's turn, the newest at
/// the bottom, above the dock. It opens where reading starts: at "While you were away" when there is a catch-up (the
/// first unread), else at the top of the latest turn; never past the bottom.
class Conversation extends StatefulWidget {
  const Conversation({super.key, required this.home, this.catchUp = const [], this.briefing});

  final SysopHome home;

  /// The agents with a summary you had not seen when the chat opened: the sysop's catch-up, at the bottom, under
  /// "While you were away".
  final List<AgentCard> catchUp;

  /// Optional structured N4 briefing (`GET /m/v1/briefing`), enriching catch-up when capability `briefing` is present.
  final BriefingCatchUp? briefing;

  @override
  State<Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<Conversation> {
  final _scroll = ScrollController();
  final _anchor = GlobalKey(debugLabel: 'conversation-anchor');
  bool _placed = false;

  SysopHome get home => widget.home;
  List<AgentCard> get catchUp => widget.catchUp;
  BriefingCatchUp? get briefing => widget.briefing;
  bool get _hasBriefingCatchUp => briefing != null;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Once, after the first layout: brings the anchor's top to the top of the view (as far as the bottom allows). The list is
  /// reversed (offset 0 is the bottom), so a larger offset shows older lines. An anchor not built yet (far above) is
  /// reached a screen at a time.
  void _place([int tries = 8]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final anchor = _anchor.currentContext?.findRenderObject() as RenderBox?;
      final view = context.findRenderObject() as RenderBox?;
      if (view == null) return;
      if (anchor == null || !anchor.attached) {
        if (tries > 0 && position.pixels < position.maxScrollExtent) {
          _scroll.jumpTo((position.pixels + position.viewportDimension * 0.8).clamp(0, position.maxScrollExtent));
          _place(tries - 1);
        }
        return;
      }
      final above = _breathing - anchor.localToGlobal(Offset.zero, ancestor: view).dy;
      final to = (position.pixels + above).clamp(0.0, position.maxScrollExtent);
      if (to != position.pixels) _scroll.jumpTo(to);
    });
  }

  /// Room left above the anchor once placed.
  static const _breathing = 12.0;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final showBriefingCatchUp = catchUp.isEmpty && _hasBriefingCatchUp;
    if (!home.hasSysop ||
        (home.turns.isEmpty && home.notes.isEmpty && home.notices.isEmpty && catchUp.isEmpty && !showBriefingCatchUp)) {
      // Nothing said yet: the sysop speaks first, where the conversation will grow (at the bottom, above the dock).
      return Align(
        alignment: Alignment.bottomLeft,
        child: SingleChildScrollView(
          key: const Key('conversation-empty'),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SysopLabel(),
              const SizedBox(height: 8),
              Text(
                home.hasSysop ? l10n.feedEmpty : l10n.feedNoSysop,
                style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
              ),
            ],
          ),
        ),
      );
    }
    // Your goals and the sysop's folded lines about agents, by time; the newest at the bottom.
    final items = <(DateTime, Widget)>[
      for (final t in home.turns) (t.createdAt, _TurnView(key: Key('turn-${t.goalId}'), turn: t)),
      for (final n in home.notes)
        (n.at, _NoteLine(key: Key('note-${n.agent.agentId}-${n.at.toIso8601String()}'), note: n)),
      for (final n in home.notices) (n.at, _SysopNoticeLine(key: Key('sysop-notify-${n.seq}'), notice: n)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    // Where reading starts: the latest turn (or the newest line, with no turn yet), unless a catch-up comes first.
    var anchor = items.indexWhere((i) => i.$2 is _TurnView);
    if (anchor < 0) anchor = 0;
    if (catchUp.isNotEmpty) {
      // The newest at the bottom: the catch-up, under its divider.
      items.insertAll(0, [(DateTime.now(), _CatchUp(agents: catchUp)), (DateTime.now(), const _AwayDivider())]);
      anchor = 1;
    } else if (showBriefingCatchUp) {
      items.insertAll(0, [
        (DateTime.now(), _BriefingCatchUp(briefing: briefing!)),
        (DateTime.now(), const _AwayDivider()),
      ]);
      anchor += 2; // the briefing is not unread: reading still starts at the latest turn
    }
    items[anchor] = (items[anchor].$1, KeyedSubtree(key: _anchor, child: items[anchor].$2));
    if (!_placed) {
      _placed = true;
      _place();
    }
    return ListView.separated(
      key: const Key('conversation'),
      controller: _scroll,
      reverse: true, // the newest at the bottom, as the design's feed is anchored there
      physics: const AlwaysScrollableScrollPhysics(), // a short conversation still pulls to refresh
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (context, i) => items[i].$2,
    );
  }
}

/// A folded line of the sysop about an agent that needs you (sysop-first-design §5): its sprite, who, what; in the
/// summary's colour. A tap opens the agent's Lens; a long press offers its quick actions (point the sysop at it).
class _NoteLine extends ConsumerWidget {
  const _NoteLine({super.key, required this.note});

  final SummaryNote note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final tone = switch (note.attention) {
      Attention.waiting => c.warning,
      Attention.failed => c.danger,
      Attention.review => c.accent,
      Attention.none => c.textMuted,
    };
    final pointedId = ref.watch(sysopHomeProvider)?.pointed?.agentId;
    final text = l10n.summaryNote(note.attention.name, note.agent.title, note.text);
    return Semantics(
      container: true,
      button: true,
      label: text,
      onTapHint: l10n.open,
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.pointAt): () => togglePoint(ref, note.agent, pointedId: pointedId),
      },
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => openLens(context, note.agent),
        onLongPress: () => showAgentActions(context, ref, note.agent, pointedId: pointedId),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4), // a taller hit, the same rhythm
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SbSprite('sysop', size: 16),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text, // .acts: mono 11.5/16
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: tone),
                ),
              ),
              const SizedBox(width: 8),
              SbIcon('chev-right', size: 12, color: c.textDim),
            ],
          ),
        ),
      ),
    );
  }
}

/// A subtle `sysop.notify` line in the conversation, matching [_NoteLine]'s rhythm without breaking layout (1.6).
class _SysopNoticeLine extends StatelessWidget {
  const _SysopNoticeLine({super.key, required this.notice});

  final SysopNotice notice;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final tone = switch (notice.level) {
      NoticeLevel.urgent => c.danger,
      NoticeLevel.warn => c.warning,
      NoticeLevel.ok => c.accent,
      NoticeLevel.unknown => c.textMuted,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SbSprite('sysop', size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              notice.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: tone),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact N4 briefing catch-up when capability `briefing` is present and no unread summaries remain (1.6).
class _BriefingCatchUp extends StatelessWidget {
  const _BriefingCatchUp({required this.briefing});

  final BriefingCatchUp briefing;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final body = SbTheme.sans(fontSize: 14, height: 1.5, color: c.text);
    final details = briefing.details;
    return Column(
      key: const Key('briefing-catch-up'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SysopLabel(),
        const SizedBox(height: 8),
        Text(briefing.headline, key: const Key('briefing-headline'), style: body),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            details.take(3).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: SbTheme.mono(fontSize: 10.5, height: 15 / 10.5, color: c.textDim),
          ),
        ],
      ],
    );
  }
}

/// The sysop's head of a turn: its sprite at 16 and its name.
class _SysopLabel extends StatelessWidget {
  const _SysopLabel();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Row(
      children: [
        const SbSprite('sysop', size: 16),
        const SizedBox(width: 10),
        Text(
          context.l10n.turnSysop,
          style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
        ),
      ],
    );
  }
}

class _TurnView extends StatelessWidget {
  const _TurnView({super.key, required this.turn});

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
        const SizedBox(height: 20),
        // .turn: the sysop's head, its actions, what it holds, its words
        const _SysopLabel(),
        if (turn.steps.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.only(left: 10),
            margin: const EdgeInsets.only(left: 7),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c.separator, width: 1.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, step) in turn.steps.indexed) ...[
                  if (i > 0) const SizedBox(height: 6),
                  _StepRow(step: step),
                ],
              ],
            ),
          ),
        ],
        if (turn.held != null) ...[const SizedBox(height: 12), HeldActionBlock(held: turn.held!)],
        if (turn.question != null) ...[const SizedBox(height: 12), QuestionBlock(question: turn.question!)],
        if (turn.reply != null) ...[
          const SizedBox(height: 12),
          SysopProse(
            turn.reply!,
            key: Key('reply-${turn.goalId}'),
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

/// `.day-div`: "While you were away", centred with hairline rules, mono 10 upper case.
class _AwayDivider extends StatelessWidget {
  const _AwayDivider();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Divider(height: 1, color: c.separator)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              context.l10n.whileYouWereAway,
              key: const Key('while-you-were-away'),
              style: SbTheme.mono(fontSize: 10, color: c.textDim).copyWith(letterSpacing: 0.8),
            ),
          ),
          Expanded(child: Divider(height: 1, color: c.separator)),
        ],
      ),
    );
  }
}

/// The sysop's catch-up: how many updates since when, then each agent as a pill (a tap opens it) with its summary's
/// first sentence cleanly aligned; under it the newest time and "catch-up".
class _CatchUp extends StatelessWidget {
  const _CatchUp({required this.agents});

  final List<AgentCard> agents;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final times = [for (final a in agents) a.summary!.at]..sort();
    String hm(DateTime t) => DateFormat.Hm(locale).format(t.toLocal());
    final body = SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.text);
    return Column(
      key: const Key('catch-up'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SysopLabel(),
        const SizedBox(height: 8),
        Text(l10n.catchUpSince(agents.length, hm(times.first)), style: body.copyWith(color: c.textMuted)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.separator),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, a) in agents.indexed) ...[
                if (i > 0) ...[
                  const SizedBox(height: 10),
                  Divider(height: 1, color: c.separator),
                  const SizedBox(height: 10),
                ],
                // The agent's whole entry opens its Lens: a finger-sized target (the pill alone was 22 px tall), one
                // button named for the agent, its sentence (and any link in it) inside.
                Semantics(
                  container: true,
                  button: true,
                  label: a.title,
                  onTap: () => openLens(context, a),
                  child: InkWell(
                    key: Key('catch-up-${a.agentId}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => openLens(context, a),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _AgentPill(agent: a),
                        const SizedBox(height: 6),
                        LinkedText(a.summary!.firstSentence, style: body, agentId: a.agentId, self: a.agentId),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.catchUpMeta(hm(times.last)),
          style: SbTheme.mono(fontSize: 10.5, height: 15 / 10.5, color: c.textDim),
        ),
      ],
    );
  }
}

/// `.agent-pill`: an agent's sprite and name in a capsule (its entry around it is what a tap opens).
class _AgentPill extends StatelessWidget {
  const _AgentPill({required this.agent});

  final AgentCard agent;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 2, 7, 2),
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: c.separator),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SbSprite(agent.sprite, size: 16),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                agent.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.sans(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
