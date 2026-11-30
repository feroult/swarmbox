import '../../agents/domain/agent_card.dart';

/// The sysop's context of a session, as the Lens says it.
enum LensContext { ready, preparing, off, none }

/// One thing the sysop did in this tab.
final class LensStep {
  const LensStep({required this.label, required this.done, required this.at});

  final String label;

  /// Ended (✓), or still going (●).
  final bool done;
  final DateTime at;
}

/// Screen 06, an agent's Lens, as plain values.
final class Lens {
  const Lens({
    required this.card,
    required this.cwd,
    required this.steps,
    required this.stepsToday,
    this.base,
    this.context,
    this.stateSince,
  });

  final AgentCard card;

  /// Its folder, with the home as ~.
  final String cwd;

  /// The branch it merges into, when it runs in a worktree.
  final String? base;
  final LensContext? context;

  /// When its state last changed, in the box's time.
  final DateTime? stateSince;

  /// The sysop's last actions in this tab, oldest first.
  final List<LensStep> steps;

  /// How many of them were today.
  final int stepsToday;
}
