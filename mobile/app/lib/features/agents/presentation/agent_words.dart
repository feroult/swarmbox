import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/agent_card.dart';

/// How an agent's state is said and shown, the same on every screen.
extension AgentWords on AgentCard {
  /// `working 83%`, `blocked`, `done`.
  String statusText(BuildContext context) {
    final l10n = context.l10n;
    if (status == AgentStatus.working && progress != null) return l10n.agentWorkingProgress(progress!);
    return l10n.agentStatus(status.name);
  }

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
    ?branch,
    if (summary case final s?) s.stale ? '${s.firstSentence} (${context.l10n.summaryStale})' : s.firstSentence,
  ].join(', ');

  /// The colour of its line: the summary's attention (waiting amber, failed red, review the accent); blocked is amber.
  SbTone get noteTone => switch (summary?.attention) {
    Attention.waiting => SbTone.waiting,
    Attention.failed => SbTone.failed,
    Attention.review => SbTone.review,
    _ => status == AgentStatus.blocked ? SbTone.waiting : SbTone.plain,
  };
}
