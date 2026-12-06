import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';

/// The states a card says with an icon and a word (the Studio's card-status.js, never its ASCII glyphs): what the
/// agent is doing, and where the work of its worktree stands.
enum SbState {
  // The agent axis.
  starting,
  working,
  blocked,
  error,
  stuck,
  done,
  idle,

  /// Jobs a finished turn left running (a dev server).
  background,

  // The work axis.
  /// Files changed and not committed.
  changed,

  /// Commits not merged into its base yet.
  unmerged,
  conflict,
  merged,
}

/// One state's platform icon in its tone, always beside its word (never colour alone).
class SbStateIcon extends StatelessWidget {
  const SbStateIcon(this.state, {super.key, this.size = 14});

  final SbState state;
  final double size;

  /// The Material Symbols glyph of [state].
  static IconData iconOf(SbState state) => switch (state) {
    SbState.starting => Icons.hourglass_top_rounded,
    SbState.working => Icons.bolt_rounded,
    SbState.blocked => Icons.front_hand_rounded,
    SbState.error => Icons.error_rounded,
    SbState.stuck => Icons.help_rounded,
    SbState.done => Icons.check_circle_rounded,
    SbState.idle => Icons.bedtime_rounded,
    SbState.background => Icons.sync_rounded,
    SbState.changed => Icons.edit_rounded,
    SbState.unmerged => Icons.arrow_upward_rounded,
    SbState.conflict => Icons.warning_rounded,
    SbState.merged => Icons.done_all_rounded,
  };

  /// The colour [state] is said in, from the theme.
  static Color toneOf(SbColors c, SbState state) => switch (state) {
    SbState.starting || SbState.working => c.accentBright,
    SbState.blocked || SbState.stuck || SbState.changed => c.warning,
    SbState.error || SbState.conflict => c.danger,
    SbState.done || SbState.merged => c.success,
    SbState.idle || SbState.background || SbState.unmerged => c.textMuted,
  };

  @override
  Widget build(BuildContext context) => Icon(iconOf(state), size: size, color: toneOf(SbColors.of(context), state));
}
