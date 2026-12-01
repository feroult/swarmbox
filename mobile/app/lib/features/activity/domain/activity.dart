import '../../agents/domain/agent_card.dart';
import '../../sysop/domain/sysop_home.dart';
import '../../sysop/domain/turn.dart';

/// Screen 09, as plain values (ux §3): what needs you, the day's goals, the sysop itself.
final class Activity {
  const Activity({
    required this.held,
    required this.questions,
    required this.agents,
    required this.today,
    required this.hasSysop,
    this.sysopActivity = SysopActivity.unknown,
    this.sentence,
    this.autonomy = AutonomyLevel.unknown,
  });

  /// The sysop's actions held for you, oldest first.
  final List<HeldAction> held;

  /// The sysop's open questions.
  final List<SysopQuestion> questions;

  /// The agents that need you, and why.
  final List<(AgentCard, AgentNeed)> agents;

  /// The goals asked today, the newest first.
  final List<Turn> today;

  final bool hasSysop;
  final SysopActivity sysopActivity;
  final String? sentence;
  final AutonomyLevel autonomy;

  int get needsYouCount => held.length + questions.length + agents.length;

  /// Nothing needs you and nothing was asked today: the empty state.
  bool get isQuiet => needsYouCount == 0 && today.isEmpty;
}
