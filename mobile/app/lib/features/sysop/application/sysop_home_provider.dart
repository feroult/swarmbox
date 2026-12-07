import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_clock.dart';
import '../../../core/connection/box_link.dart';
import '../../agents/application/agent_cards.dart';
import '../../agents/domain/agent_card.dart';
import '../../connection/application/connection_provider.dart';
import '../domain/briefing_catch_up.dart';
import '../domain/sysop_home.dart';
import '../domain/turn.dart';
import 'commands.dart';
import 'summary_notes.dart';
import 'unread_provider.dart';

export 'commands.dart';

/// What you point at (ux §4). Until you choose, the target of the live goal is pointed at (screen 04: steering goes to
/// it); a tap points at another agent, a tap on the pointed one clears it.
sealed class PointChoice {
  const PointChoice();
}

/// Not chosen: the live goal's target.
final class FollowGoal extends PointChoice {
  const FollowGoal();
}

/// Chosen: an agent, or nothing ([agentId] null).
final class Chosen extends PointChoice {
  const Chosen(this.agentId);

  final String? agentId;
}

final pointedAgentProvider = NotifierProvider<PointedAgent, PointChoice>(PointedAgent.new);

class PointedAgent extends Notifier<PointChoice> {
  @override
  PointChoice build() => const FollowGoal();

  /// Points at [agentId], or clears it when it is the one pointed at now ([current]).
  void toggle(String agentId, {String? current}) => state = Chosen(current == agentId ? null : agentId);

  void clear() => state = const Chosen(null);
}

/// Before screen 04 has a box to show: the paired boxes still loading, no box (Connect), or a box not answered yet.
enum SysopStart { loading, noBox, reaching }

final sysopStartProvider = Provider<SysopStart>((ref) {
  if (!ref.watch(boxLinkSettledProvider)) return SysopStart.loading;
  return ref.watch(boxLinkProvider) == null ? SysopStart.noBox : SysopStart.reaching;
});

/// The linked box's name, while it has not answered yet.
final linkedBoxNameProvider = Provider<String?>((ref) => ref.watch(boxLinkProvider)?.meta.name);

/// Screen 04 from the linked box; null without one.
final sysopHomeProvider = Provider<SysopHome?>((ref) {
  final link = ref.watch(boxLinkProvider);
  final snapshot = ref.watch(boxSnapshotProvider).value;
  if (link == null || snapshot == null) return null;
  final cards = {for (final a in snapshot.agents) a.agentId: agentCard(a)};
  // The rail keeps the Studio's grouping: by folder, in the folders' order, then by tab (the design's 04).
  final folderOrder = {for (final (i, f) in snapshot.folders.indexed) f.folderId: i};
  int folderOf(wire.Agent a) => folderOrder[a.folderId] ?? folderOrder.length;
  final railAgents = [
    for (final a in snapshot.agents)
      if (a.kind != wire.AgentKind.shell) a,
  ]..sort((a, b) => folderOf(a) != folderOf(b) ? folderOf(a).compareTo(folderOf(b)) : a.index.compareTo(b.index));
  final goals = snapshot.sysop?.goals ?? const <wire.Goal>[];
  // A schedule's run never points the dock at its tab: only a goal of yours does.
  final liveTarget = goals.where((g) => g.isLive && g.automationId == null).lastOrNull?.targetAgentId;
  final shown = ref.watch(shownWordsProvider);
  final pointedId = switch (ref.watch(pointedAgentProvider)) {
    FollowGoal() => liveTarget,
    Chosen(:final agentId) => agentId,
  };
  final status = ref.watch(boxLinkStatusProvider).value ?? link.status;
  return SysopHome(
    boxName: link.meta.name,
    agents: [for (final a in railAgents) cards[a.agentId]!],
    turns: _withBackTimes([for (final g in goals) _turn(g, snapshot, cards, shown)]),
    hasSysop: snapshot.sysop != null,
    mark: switch (link.kind) {
      LinkKind.box => SourceMark.none,
      LinkKind.demo => SourceMark.demo,
      LinkKind.studio => SourceMark.readOnly,
    },
    // An agent that is gone is no longer pointed at.
    pointed: pointedId == null ? null : cards[pointedId],
    link: healthOf(status.health),
    lastLive: status.lastLive,
    notes: ref.watch(summaryNotesProvider),
    notices: ref.watch(sysopNoticesProvider),
    unable: ref.watch(unableProvider),
    sysopActivity: switch (snapshot.sysop?.state) {
      null || wire.SysopState.unknown => SysopActivity.unknown,
      wire.SysopState.off => SysopActivity.off,
      wire.SysopState.idle => SysopActivity.idle,
      wire.SysopState.queued => SysopActivity.queued,
      wire.SysopState.working => SysopActivity.working,
      wire.SysopState.approval => SysopActivity.approval,
      wire.SysopState.countdown => SysopActivity.countdown,
      wire.SysopState.done => SysopActivity.done,
      wire.SysopState.stopped => SysopActivity.stopped,
      wire.SysopState.failed => SysopActivity.failed,
    },
    sysopSentence: snapshot.sysop?.sentence,
    sysopDown: switch (snapshot.sysop) {
      null => false,
      final s => !s.up || s.bus == wire.BusState.down,
    },
    autonomy: switch (snapshot.sysop?.autonomy) {
      null || wire.Autonomy.unknown => AutonomyLevel.unknown,
      wire.Autonomy.fullAuto => AutonomyLevel.fullAuto,
      wire.Autonomy.auto => AutonomyLevel.auto,
      wire.Autonomy.confirmRisky => AutonomyLevel.confirmRisky,
      wire.Autonomy.confirmAll => AutonomyLevel.confirmAll,
    },
  );
});

/// How long a held action or a question still has, in the box's time; null without a deadline. Zero when it is past.
final timeLeftProvider = Provider.family<Duration?, DateTime?>((ref, deadline) {
  if (deadline == null) return null;
  final left = deadline.difference(ref.watch(boxNowProvider));
  return left.isNegative ? Duration.zero : left;
});

/// Structured N4 micro-briefing (`GET /m/v1/briefing`), fetched when the box advertises capability `briefing` (1.6).
final briefingProvider = FutureProvider<wire.Briefing?>((ref) async {
  final link = ref.watch(boxLinkProvider);
  if (link == null || !link.capabilities.contains('briefing')) return null;
  final since = ref.read(seenSummariesProvider.notifier).seenSeq;
  try {
    return await link.getBriefing(since: since);
  } on Object {
    return null;
  }
});

/// The briefing as the conversation's catch-up line; null when there is no briefing, it has no headline or it names nothing.
final briefingCatchUpProvider = Provider<BriefingCatchUp?>((ref) {
  final b = ref.watch(briefingProvider).value;
  if (b == null || b.headline.isEmpty) return null;
  final details = [
    for (final item in b.needsYou) item.title,
    for (final item in b.completed) item.title,
    for (final w in b.worktreesReady) '${w.branch} → ${w.base}',
  ];
  return details.isEmpty ? null : BriefingCatchUp(headline: b.headline, details: details);
});

/// The words of each turn already on screen, by goal id (the Studio's G85): a final reply is never rewritten, and a
/// snapshot or a replay without them (a reconnect, a restart of the sysop) never blanks or shortens what was shown. One
/// per linked box, for the app's session.
final class ShownWords {
  /// The words last shown of a goal that is not final yet.
  final Map<String, String> live = {};

  /// The words of a final goal, and whether they were on screen before it failed or stopped.
  final Map<String, (String?, bool)> frozen = {};

  static const _max = 300;

  /// What [g]'s turn shows: its words, and whether they came before its failure or stop.
  (String?, bool) of(wire.Goal g) {
    final known = frozen[g.goalId];
    if (known != null) return known;
    final text = g.reply == null || g.reply!.isEmpty ? null : g.reply;
    final was = live[g.goalId];
    // `text` shows all `was` showed (less its last 2 characters: a streaming cursor, a half-drawn mark)
    bool extendsWas() =>
        was == null || (text ?? '').startsWith(was.substring(0, (was.length - 2).clamp(0, was.length)));
    if (g.isLive) {
      final main = text == null || (!extendsWas() && was!.startsWith(text)) ? was ?? text : text;
      if (main != null) live[g.goalId] = main;
      return (main, false);
    }
    final ended = switch (g.state) {
      // a failure or a stop after words already shown: they stay, and the end is said under them
      wire.GoalState.failed || wire.GoalState.stopped when was != null && !extendsWas() => (was, true),
      _ => (text ?? was, false),
    };
    live.remove(g.goalId);
    frozen[g.goalId] = ended;
    if (frozen.length > _max) frozen.remove(frozen.keys.first);
    return ended;
  }
}

final shownWordsProvider = Provider<ShownWords>((ref) {
  ref.watch(boxLinkProvider.select((l) => l?.meta.boxId));
  return ShownWords();
});

/// Each failure whose cause passes (quota, login, overload) with when a goal that came after it worked: it reads in the
/// past ("quota back 13:21").
List<Turn> _withBackTimes(List<Turn> turns) => [
  for (final t in turns)
    if (t.phase == GoalPhase.failed && (t.failure?.passes ?? false))
      t.withBackAt(
        turns
            .where((o) => o.phase == GoalPhase.done && o.createdAt.isAfter(t.createdAt))
            .map((o) => o.endedAt ?? o.createdAt)
            .fold<DateTime?>(null, (m, e) => m == null || e.isBefore(m) ? e : m),
      )
    else
      t,
];

/// The first line the box puts on a timer run's goal (sysop automations.frame).
final _frame = RegExp(r'^\[automation [^\n]*\]\n');

Turn _turn(wire.Goal g, wire.Snapshot s, Map<String, AgentCard> cards, ShownWords shown) {
  final approval = s.pending.approvals.where((a) => a.goalId == g.goalId).firstOrNull;
  final question = s.pending.questions.where((q) => q.goalId == g.goalId).firstOrNull;
  final (reply, wordsBeforeEnd) = shown.of(g);
  return Turn(
    goalId: g.goalId,
    // A timer run's text starts with the box's frame (`[automation a2 (every 10 min, run 4, …)]`): the prompt is under it.
    text: g.automationId == null ? g.text : g.text.replaceFirst(_frame, ''),
    automationId: g.automationId,
    automationName: g.automationName,
    automationRun: g.automationRun,
    quiet: g.quiet ?? false,
    late: g.late ?? false,
    failure: g.state != wire.GoalState.failed
        ? null
        : switch (g.errorCode) {
            wire.GoalErrorCode.lost => GoalFailure.lost,
            wire.GoalErrorCode.queueFull => GoalFailure.queueFull,
            wire.GoalErrorCode.serviceStopped => GoalFailure.serviceStopped,
            wire.GoalErrorCode.diskFull => GoalFailure.diskFull,
            wire.GoalErrorCode.internal => GoalFailure.internal,
            wire.GoalErrorCode.brainLogin => GoalFailure.brainLogin,
            wire.GoalErrorCode.brainQuota => GoalFailure.brainQuota,
            wire.GoalErrorCode.brainOverloaded => GoalFailure.brainOverloaded,
            wire.GoalErrorCode.brainTimeout => GoalFailure.brainTimeout,
            wire.GoalErrorCode.brainExit => GoalFailure.brainExit,
            wire.GoalErrorCode.brainError => GoalFailure.brainError,
            wire.GoalErrorCode.incomplete => GoalFailure.incomplete,
            wire.GoalErrorCode.unknown || null => GoalFailure.other,
          },
    failureUntil: g.errorCode == wire.GoalErrorCode.brainQuota ? g.errorUntil : null,
    endedAt: g.endedAt,
    wordsBeforeEnd: wordsBeforeEnd,
    origin: switch (g.source) {
      wire.GoalSource.voice || wire.GoalSource.appVoice => GoalOrigin.voice,
      wire.GoalSource.app || wire.GoalSource.appExplain => GoalOrigin.typed,
      wire.GoalSource.web || wire.GoalSource.panel => GoalOrigin.studio,
      wire.GoalSource.cockpit => GoalOrigin.cockpit,
      wire.GoalSource.cli => GoalOrigin.cli,
      wire.GoalSource.agent => GoalOrigin.agent,
      wire.GoalSource.schedule => GoalOrigin.schedule,
      wire.GoalSource.trigger => GoalOrigin.trigger,
      wire.GoalSource.other || wire.GoalSource.unknown => GoalOrigin.other,
    },
    createdAt: g.createdAt,
    live: g.isLive,
    phase: switch (g.state) {
      wire.GoalState.queued => GoalPhase.queued,
      wire.GoalState.running => GoalPhase.running,
      wire.GoalState.waiting => GoalPhase.waiting,
      wire.GoalState.done => GoalPhase.done,
      wire.GoalState.failed => GoalPhase.failed,
      wire.GoalState.stopped => GoalPhase.stopped,
      wire.GoalState.unknown => GoalPhase.unknown,
    },
    steps: [
      for (final step in g.steps)
        StepLine(step.label, fn: step.fn, switch (step.state) {
          wire.StepState.ok => StepMark.done,
          wire.StepState.running || wire.StepState.unknown => StepMark.live,
          wire.StepState.failed => StepMark.failed,
        }),
    ],
    target: g.targetAgentId == null ? null : cards[g.targetAgentId],
    reply: reply,
    held: approval == null
        ? null
        : HeldAction(
            approvalId: approval.approvalId,
            countdown: approval.mode == wire.ApprovalMode.countdown,
            risk: switch (approval.risk) {
              wire.Risk.low => Risk.low,
              wire.Risk.medium => Risk.medium,
              wire.Risk.high => Risk.high,
              wire.Risk.unknown => Risk.unknown,
            },
            reasons: approval.reasons,
            text: approval.text,
            agentTitle: approval.agentId == null ? null : cards[approval.agentId]?.title,
            deadline: approval.deadline,
          ),
    question: question == null
        ? null
        : SysopQuestion(
            questionId: question.questionId,
            text: question.text,
            options: question.options,
            deadline: question.deadline,
          ),
  );
}
