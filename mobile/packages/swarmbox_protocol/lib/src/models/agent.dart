import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import 'enums.dart';

part 'agent.freezed.dart';
part 'agent.g.dart';

/// A tab of the box: an agent or a shell (agent.schema.json).
@freezed
abstract class Agent with _$Agent {
  const factory Agent({
    /// The herdr-core terminal address (`t3`, `t1k`: base 36): stable while the daemon lives, never reused.
    required String agentId,

    /// The tab's position, from 1: what the screens call "tab 1".
    required int index,
    required String title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) required AgentKind kind,
    @JsonKey(unknownEnumValue: AgentState.unknown) required AgentState state,
    int? progress,

    /// The status line the program reported (`pytest -q · 118 of 142`).
    String? message,

    /// While blocked: what it waits for (`permission`).
    String? blockedKind,

    /// The process in the foreground.
    String? program,

    /// With the box user's home as `~`.
    required String cwd,
    required String folderId,
    String? branch,
    AgentWorktree? worktree,
    @JsonKey(unknownEnumValue: SessionContext.unknown) SessionContext? context,
    required bool isActive,
    @NullableTimestampConverter() DateTime? stateSince,
    String? pinId,
  }) = _Agent;

  factory Agent.fromJson(Map<String, Object?> json) => _$AgentFromJson(json);
}

/// The worktree a tab runs in: its branch and the branch it came from.
@freezed
abstract class AgentWorktree with _$AgentWorktree {
  const factory AgentWorktree({required String branch, required String base}) = _AgentWorktree;

  factory AgentWorktree.fromJson(Map<String, Object?> json) => _$AgentWorktreeFromJson(json);
}
