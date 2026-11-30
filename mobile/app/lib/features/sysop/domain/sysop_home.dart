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
    this.unable,
  });

  /// The sysop's folded lines about agents that need you, oldest first.
  final List<SummaryNote> notes;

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

  /// An action waits for Allow (the head says `allow?`).
  bool get allowPending => turns.any((t) => t.held != null);

  /// Something waits for you: an action, a question, a blocked agent (the bell's dot; 03 §3.5).
  bool get needsYou =>
      allowPending || turns.any((t) => t.question != null) || agents.any((a) => a.status == AgentStatus.blocked);

  /// A goal is queued, running or held: Stop shows, and the capsule steers it.
  bool get goalLive => turns.any((t) => t.live);
}
