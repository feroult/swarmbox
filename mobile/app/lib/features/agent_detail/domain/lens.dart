import '../../agents/domain/agent_card.dart';

/// The sysop's context of a session, as the Lens says it.
enum LensContext { ready, preparing, off, none }

/// One thing the sysop did in this tab.
final class LensStep {
  const LensStep({required this.label, required this.done, required this.at, this.failed = false});

  final String label;

  /// Ended (✓), or still going (●).
  final bool done;

  /// Ended in a failure (✕).
  final bool failed;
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

/// The tab's screen on its Lens (sysop-first-design §3.9): the box's redacted text, for debugging.
final class ScreenText {
  const ScreenText({this.lines = const [], this.loaded = false, this.failed = false, this.altScreen = false});

  /// The last lines, oldest first, secrets replaced.
  final List<String> lines;

  /// A screen came at least once.
  final bool loaded;

  /// The last read failed (the last screen, if any, stays).
  final bool failed;

  /// A full-screen program is on (an editor, a TUI).
  final bool altScreen;
}
