import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../domain/agent_card.dart';

/// An agent of the box as the screens show it, with what it does this second when it pulses.
AgentCard agentCard(wire.Agent a, {AgentPulse? pulse}) => AgentCard(
  agentId: a.agentId,
  index: a.index,
  title: a.title,
  sprite: spriteOf(a.kind),
  kindName: a.kind == wire.AgentKind.unknown ? 'agent' : a.kind.name,
  isShell: a.kind == wire.AgentKind.shell,
  status: switch (a.state) {
    wire.AgentState.idle => AgentStatus.idle,
    wire.AgentState.working => AgentStatus.working,
    wire.AgentState.blocked => AgentStatus.blocked,
    wire.AgentState.done => AgentStatus.done,
    wire.AgentState.error => AgentStatus.error,
    // Stalled is working, silent too long (the Studio's `stuck?`): not a block, nothing waits for you.
    wire.AgentState.stalled => AgentStatus.working,
    wire.AgentState.unknown => AgentStatus.unknown,
  },
  progress: a.progress,
  message: a.message,
  branch: a.branch,
  base: a.worktree?.base,
  blockedKind: a.blockedKind,
  summary: a.summary == null ? null : tabSummary(a.summary!, a),
  dialog: a.dialog == null ? null : agentDialog(a.dialog!),
  stuck: a.state == wire.AgentState.stalled,
  starting:
      a.context == wire.SessionContext.preparing &&
      (a.state == wire.AgentState.working || a.state == wire.AgentState.idle),
  background: a.background,
  since: a.stateSince,
  pulse: a.state == wire.AgentState.working ? pulse : null,
);

/// Where a worktree's work stands, from what the box says of it.
WorkAxis workAxisOf(wire.Worktree w) =>
    WorkAxis.of(ahead: w.ahead, uncommitted: w.uncommitted, canMerge: w.canMerge, conflicts: w.conflicts, base: w.base);

/// Maps a wire [wire.DialogDescriptor] to a plain [AgentDialog].
AgentDialog agentDialog(wire.DialogDescriptor d) => AgentDialog(
  dialogId: d.dialogId,
  title: d.title,
  detail: d.detail,
  rawLensFallback: d.fallback == wire.DialogFallback.rawLens,
  options: [
    for (final o in d.options)
      AgentDialogOption(
        id: o.id,
        label: o.label,
        tone: switch (o.style) {
          wire.DialogOptionStyle.primary => DialogOptionTone.primary,
          wire.DialogOptionStyle.secondary => DialogOptionTone.secondary,
          wire.DialogOptionStyle.danger => DialogOptionTone.danger,
          wire.DialogOptionStyle.unknown => DialogOptionTone.unknown,
        },
      ),
  ],
);

/// A tab's summary as the screens show it: stale when the tab changed state after it was written.
TabSummary tabSummary(wire.AgentSummary s, wire.Agent a) => TabSummary(
  text: s.text,
  attention: switch (s.attention) {
    wire.SummaryAttention.waiting => Attention.waiting,
    wire.SummaryAttention.failed => Attention.failed,
    wire.SummaryAttention.review => Attention.review,
    wire.SummaryAttention.none || wire.SummaryAttention.unknown => Attention.none,
  },
  at: s.at,
  cause: switch (s.trigger) {
    wire.SummaryTrigger.turn => SummaryCause.turn,
    wire.SummaryTrigger.done => SummaryCause.done,
    wire.SummaryTrigger.blocked => SummaryCause.blocked,
    wire.SummaryTrigger.cwd => SummaryCause.cwd,
    wire.SummaryTrigger.asked => SummaryCause.asked,
    wire.SummaryTrigger.catchup => SummaryCause.catchup,
    wire.SummaryTrigger.unknown => SummaryCause.other,
  },
  // Stale once the tab moved to another state after it was written (back to work, or a new dialog): found end to end, a
  // summary of a block kept showing after the agent had moved on.
  stale: a.state != s.state && a.stateSince != null && s.at.isBefore(a.stateSince!),
);

/// The sprite of an agent of [kind] (swarmbox_ui's ids; the generic agent for one the app has no sprite for).
String spriteOf(wire.AgentKind kind) => switch (kind) {
  wire.AgentKind.claude => 'claude',
  wire.AgentKind.codex => 'codex',
  wire.AgentKind.opencode => 'opencode',
  wire.AgentKind.agy => 'agy',
  wire.AgentKind.shell => 'shell',
  wire.AgentKind.other || wire.AgentKind.unknown => 'agent',
};
