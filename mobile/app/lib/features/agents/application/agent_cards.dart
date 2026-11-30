import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../domain/agent_card.dart';

/// An agent of the box as the screens show it.
AgentCard agentCard(wire.Agent a) => AgentCard(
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
    wire.AgentState.unknown => AgentStatus.unknown,
  },
  progress: a.progress,
  message: a.message,
  branch: a.branch,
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
