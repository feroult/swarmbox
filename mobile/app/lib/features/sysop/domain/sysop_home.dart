import '../../agents/domain/agent_card.dart';
import '../../connection/domain/connection_info.dart';
import 'turn.dart';

/// Why a command cannot be sent now: this view only reads the box, the link is not live (on its way, lost, a sign-in
/// needed, an update needed), or (for Speak) the box has no voice service.
enum Unable { readOnly, connecting, offline, signIn, update, noVoice }

/// A folded line of the sysop in the conversation (sysop-first-design §5): an agent's summary that needs you, made in
/// the app when it arrived, once per summary. A tap points at the agent.
final class SummaryNote {
  const SummaryNote({required this.agent, required this.text, required this.attention, required this.at});

  final AgentCard agent;

  /// The summary's first sentence.
  final String text;
  final Attention attention;

  /// When the summary was written, in the box's time: where the line sits among the turns.
  final DateTime at;
}

/// Severity level of a `sysop.notify` notice in the conversation (1.6).
enum NoticeLevel { ok, warn, urgent, unknown }

/// A subtle `sysop.notify` notice routed by the attention engine (1.6).
final class SysopNotice {
  const SysopNotice({required this.text, required this.level, required this.at, required this.seq});

  final String text;
  final NoticeLevel level;
  final DateTime at;
  final String seq;
}

/// What the sysop is doing, as the head says it (the Studio's states: `approval` is `allow?`, `countdown` sending).
enum SysopActivity { off, idle, queued, working, approval, countdown, done, stopped, failed, unknown }

/// How much the sysop does alone (the Studio's autonomy levels), from the most to the least.
enum AutonomyLevel { fullAuto, auto, confirmRisky, confirmAll, unknown }

/// Why an agent is in Needs you: its own dialog is open, its summary says it waits for you, or it failed.
enum AgentNeed { blocked, waiting, failed }

/// Where the state on screen comes from, when it is not a paired box: the demo, or a read-only view of the Studio.
enum SourceMark { none, demo, readOnly }

/// Screen 04, as plain values: the box, its agents on the rail, the conversation, what you point at.
final class SysopHome {
  const SysopHome({
    required this.boxName,
    required this.agents,
    required this.turns,
    required this.hasSysop,
    this.mark = SourceMark.none,
    this.pointed,
    this.link = ConnectionHealth.live,
    this.lastLive,
    this.notes = const [],
    this.notices = const [],
    this.unable,
    this.sysopActivity = SysopActivity.unknown,
    this.sysopSentence,
    this.autonomy = AutonomyLevel.unknown,
    this.sysopDown = false,
  });

  /// What the sysop is doing now (the head's second line); [SysopActivity.unknown] without a sysop.
  final SysopActivity sysopActivity;

  /// One line of what it is doing, in its words.
  final String? sysopSentence;

  /// How much it does alone.
  final AutonomyLevel autonomy;

  /// The box has a sysop but its service is down or its bus lost: the conversation stays readable, and a line says it
  /// restarts (the Studio's down panel).
  final bool sysopDown;

  /// The sysop's folded lines about agents that need you, oldest first.
  final List<SummaryNote> notes;

  /// Subtle `sysop.notify` notices routed by the attention engine, oldest first (1.6).
  final List<SysopNotice> notices;

  /// Why commands cannot be sent now; null when they can.
  final Unable? unable;

  final String boxName;

  /// The rail: the agents, not the shells, in tab order.
  final List<AgentCard> agents;

  /// The conversation, oldest first.
  final List<Turn> turns;
  final bool hasSysop;

  /// Where the box's state comes from, when the head must say it.
  final SourceMark mark;

  /// The agent you point at: the target of what you say next.
  final AgentCard? pointed;

  /// Where the link to the box is: the head says when it is not live.
  final ConnectionHealth link;

  /// When the box was last followed live (the head's "offline since").
  final DateTime? lastLive;

  int get busy => agents.where((a) => a.isBusy).length;

  /// When the sysop last said or heard something: the newest goal, folded line or summary of an agent; null when none.
  DateTime? get lastActivity {
    DateTime? last;
    void see(DateTime? t) {
      if (t != null && (last == null || t.isAfter(last!))) last = t;
    }

    for (final t in turns) {
      see(t.createdAt);
    }
    for (final n in notes) {
      see(n.at);
    }
    for (final a in agents) {
      see(a.summary?.at);
    }
    return last;
  }

  /// An action waits for Allow (the head says `allow?`).
  bool get allowPending => turns.any((t) => t.held != null);

  /// Why [agent] needs you, if it does: its own dialog first, then what its summary says (waiting, failed).
  static AgentNeed? needOf(AgentCard agent) {
    if (agent.status == AgentStatus.blocked) return AgentNeed.blocked;
    return switch (agent.summary?.attention) {
      Attention.waiting when !agent.summary!.stale => AgentNeed.waiting,
      Attention.failed when !agent.summary!.stale => AgentNeed.failed,
      _ => null,
    };
  }

  /// The agents that need you, in the rail's order (Activity's Needs you).
  List<(AgentCard, AgentNeed)> get agentsInNeed => [
    for (final a in agents)
      if (needOf(a) case final need?) (a, need),
  ];

  /// How many things wait for you: held actions, open questions, agents that need you (the bell's count, Activity's
  /// Needs you; 03 §3.5).
  int get needsYouCount =>
      turns.where((t) => t.held != null).length + turns.where((t) => t.question != null).length + agentsInNeed.length;

  /// Something waits for you (the bell's dot).
  bool get needsYou => needsYouCount > 0;

  /// A goal of yours is queued, running or held: Stop shows, and the capsule steers it. A schedule's or a trigger's run
  /// never changes the dock under you: it is stopped from its row.
  bool get goalLive => turns.any((t) => t.live && !t.isTimerRun);
}
