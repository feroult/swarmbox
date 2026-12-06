import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/agent_card.dart';

/// How an agent's state is said and shown, the same on every screen.
extension AgentWords on AgentCard {
  /// `working 83%`, `blocked`, `stuck?`: the agent axis in a word.
  String statusText(BuildContext context) {
    final l10n = context.l10n;
    final shown = shownProgress;
    if (axis == AgentAxis.working && shown != null) return l10n.cardWorkingProgress(shown);
    return l10n.cardAxis(axis.name);
  }

  /// The agent axis's icon.
  SbState get stateIcon => stateOfAxis(axis);

  /// Its jobs left running, in words (`2 in background`), or null without any.
  String? backgroundText(BuildContext context) =>
      axis == AgentAxis.idle && (background ?? 0) > 0 ? context.l10n.cardBackground(background!) : null;

  /// Its next step in words, or null.
  String? nextStepText(BuildContext context) => switch (nextStep) {
    final step? => context.l10n.cardNext(step.name),
    null => null,
  };

  SbDot get dot => switch (status) {
    AgentStatus.working => SbDot.working,
    AgentStatus.blocked => SbDot.blocked,
    AgentStatus.done => SbDot.done,
    AgentStatus.error => SbDot.error,
    AgentStatus.idle || AgentStatus.unknown => SbDot.idle,
  };

  /// What a screen reader says: name, agent, state, branch (05: the tile's label), then the sysop's summary (and that
  /// it is from before your last request).
  String semanticsLabel(BuildContext context) => [
    title,
    kindName,
    statusText(context),
    ?backgroundText(context),
    if (work case final w?) w.text(context),
    ?branch,
    if (summary case final s?) s.stale ? '${s.firstSentence} (${context.l10n.summaryStale})' : s.firstSentence,
  ].join(', ');
}

/// The icon of an agent axis.
SbState stateOfAxis(AgentAxis axis) => switch (axis) {
  AgentAxis.starting => SbState.starting,
  AgentAxis.working => SbState.working,
  AgentAxis.blocked => SbState.blocked,
  AgentAxis.error => SbState.error,
  AgentAxis.stuck => SbState.stuck,
  AgentAxis.done => SbState.done,
  AgentAxis.idle => SbState.idle,
};

/// How a worktree's work is said and shown.
extension WorkWords on WorkAxis {
  /// `3 uncommitted`, `4 to merge`, `conflict`, `in main`.
  String text(BuildContext context) => context.l10n.cardWork(kind.name, n, base);

  SbState get stateIcon => switch (kind) {
    WorkKind.changed => SbState.changed,
    WorkKind.unmerged => SbState.unmerged,
    WorkKind.conflict => SbState.conflict,
    WorkKind.merged => SbState.merged,
  };
}
